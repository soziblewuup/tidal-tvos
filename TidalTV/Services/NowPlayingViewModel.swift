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
    @Published private(set) var isConnected: Bool = false
    @Published private(set) var lastError: String?

    private let client = LyngdorfClient()
    private var pollingTask: Task<Void, Never>?
    private var artworkTask: Task<Void, Never>?
    private var loadedArtworkURL: URL?

    init() {
        let savedHost = UserDefaults.standard.string(forKey: Self.hostStorageKey)
        self.host = (savedHost?.isEmpty == false) ? savedHost! : Self.defaultHost
    }

    func startPolling() {
        stopPolling()
        pollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.pollOnce()
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }
    }

    func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
        artworkTask?.cancel()
        artworkTask = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func updateHost(_ newHost: String) {
        let cleaned = newHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        host = cleaned
        loadedArtworkURL = nil
        Task {
            await pollOnce()
        }
    }

    func pollOnce() async {
        do {
            let result = try await client.fetchNowPlaying(host: host)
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
        } catch {
            if Task.isCancelled { return }
            isConnected = false
            lastError = error.localizedDescription
            UIApplication.shared.isIdleTimerDisabled = false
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
