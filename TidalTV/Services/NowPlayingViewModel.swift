import Foundation
import SwiftUI
import UIKit

@MainActor
final class NowPlayingViewModel: ObservableObject {
    static let defaultHost = "192.168.178.103"
    private static let hostStorageKey = "lyngdorf_host"

    @Published var host: String {
        didSet {
            UserDefaults.standard.set(host, forKey: Self.hostStorageKey)
        }
    }

    @Published private(set) var playbackState: PlaybackState = .stopped
    @Published private(set) var currentTrack: NowPlayingTrack?
    @Published private(set) var artworkImage: UIImage?
    @Published private(set) var volumeTenthsDb: Int?
    @Published private(set) var isMuted: Bool = false
    @Published private(set) var isConnected: Bool = false
    @Published private(set) var lastError: String?

    var formattedVolume: String? {
        if isMuted {
            return "MUTED"
        }
        guard let tenths = volumeTenthsDb else { return nil }
        let db = Double(tenths) / 10.0
        if tenths > 0 {
            return String(format: "+%.1f dB", db)
        }
        return String(format: "%.1f dB", db)
    }

    private let client = LyngdorfClient()
    private let volumeClient = LyngdorfVolumeClient()
    private var eventLoopTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var loadedArtworkURL: URL?

    init() {
        let savedHost = UserDefaults.standard.string(forKey: Self.hostStorageKey)
        self.host = (savedHost?.isEmpty == false) ? savedHost! : Self.defaultHost
    }

    func startListening(forceRestart: Bool = false) {
        if !forceRestart, eventLoopTask != nil {
            return
        }
        stopListening()
        let activeHost = host
        volumeClient.start(host: activeHost) { [weak self] tenthsDb, muted in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let tenthsDb {
                    self.volumeTenthsDb = tenthsDb
                }
                if let muted {
                    self.isMuted = muted
                }
            }
        }
        eventLoopTask = Task { [weak self] in
            guard let self else { return }
            await self.runEventLoop()
        }
    }

    func stopListening() {
        eventLoopTask?.cancel()
        eventLoopTask = nil
        artworkTask?.cancel()
        artworkTask = nil
        volumeClient.stop()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func updateHost(_ newHost: String) {
        let cleaned = newHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        host = cleaned
        loadedArtworkURL = nil
        volumeTenthsDb = nil
        isMuted = false
        startListening(forceRestart: true)
    }

    private func runEventLoop() async {
        var queueId: String?

        while !Task.isCancelled {
            let currentHost = host

            do {
                if queueId == nil {
                    // Fetch current state immediately, then subscribe to the event queue.
                    let snapshot = try await client.fetchNowPlaying(host: currentHost)
                    guard !Task.isCancelled else { return }
                    applyPollResult(snapshot)

                    queueId = try await client.subscribeToPlayerEvents(host: currentHost)
                }

                guard let activeQueueId = queueId else { continue }

                // Long-poll for up to 30 seconds; returns immediately when playback changes.
                let outcome = try await client.pollPlayerEvents(
                    host: currentHost,
                    queueId: activeQueueId,
                    timeoutSeconds: 30
                )
                guard !Task.isCancelled else { return }

                isConnected = true
                lastError = nil

                switch outcome {
                case .noChange:
                    break
                case .updated(let result):
                    applyPollResult(result)
                case .refreshRequired:
                    let snapshot = try await client.fetchNowPlaying(host: currentHost)
                    guard !Task.isCancelled else { return }
                    applyPollResult(snapshot)
                }
            } catch is CancellationError {
                return
            } catch LyngdorfClientError.queueExpired {
                queueId = nil
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            } catch {
                if Task.isCancelled { return }
                queueId = nil
                isConnected = false
                lastError = error.localizedDescription
                UIApplication.shared.isIdleTimerDisabled = false
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    private func applyPollResult(_ result: LyngdorfPollResult) {
        isConnected = true
        lastError = nil

        switch result.state {
        case .playing:
            playbackState = .playing
            UIApplication.shared.isIdleTimerDisabled = true
            if let track = result.track {
                applyTrack(track)
            }

        case .paused:
            playbackState = .paused
            UIApplication.shared.isIdleTimerDisabled = false
            if let track = result.track {
                applyTrack(track)
            }

        case .transitioning:
            // Keep the previous track visible briefly to avoid flicker between tracks.
            playbackState = .transitioning
            UIApplication.shared.isIdleTimerDisabled = true
            if let track = result.track {
                applyTrack(track)
            }

        case .stopped:
            playbackState = .stopped
            UIApplication.shared.isIdleTimerDisabled = false
            withAnimation(.easeInOut(duration: 0.6)) {
                currentTrack = nil
                artworkImage = nil
            }
            loadedArtworkURL = nil
        }
    }

    private func applyTrack(_ track: NowPlayingTrack) {
        if currentTrack != track {
            withAnimation(.easeInOut(duration: 0.5)) {
                currentTrack = track
            }
        }

        if let url = track.artworkURL {
            if url != loadedArtworkURL {
                loadArtwork(from: url)
            }
        } else if loadedArtworkURL != nil {
            loadedArtworkURL = nil
            withAnimation(.easeInOut(duration: 0.5)) {
                artworkImage = nil
            }
        }
    }

    private func loadArtwork(from url: URL) {
        artworkTask?.cancel()
        artworkTask = Task { [weak self] in
            guard let self else { return }
            do {
                let data = try await self.client.fetchArtworkData(from: url)
                guard !Task.isCancelled, let image = UIImage(data: data) else { return }
                self.loadedArtworkURL = url
                withAnimation(.easeInOut(duration: 0.7)) {
                    self.artworkImage = image
                }
            } catch {
                // Leave previous artwork intact if a transient image fetch fails.
            }
        }
    }
}
