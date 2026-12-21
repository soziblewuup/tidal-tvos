import Foundation

enum LyngdorfClientError: LocalizedError {
    case invalidHost
    case invalidResponse
    case emptyPayload

    var errorDescription: String? {
        switch self {
        case .invalidHost:
            return "Invalid Lyngdorf host or IP address."
        case .invalidResponse:
            return "Unexpected response from Lyngdorf TDAI-1120."
        case .emptyPayload:
            return "No player data returned."
        }
    }
}

struct LyngdorfPollResult {
    let state: PlaybackState
    let track: NowPlayingTrack?
}

final class LyngdorfClient {
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 4
        config.timeoutIntervalForResource = 8
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }

    func fetchNowPlaying(host: String, port: Int = 8080) async throws -> LyngdorfPollResult {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty else {
            throw LyngdorfClientError.invalidHost
        }

        var components = URLComponents()
        components.scheme = "http"
        components.host = trimmedHost
        components.port = port
        components.path = "/api/getData"
        components.queryItems = [
            URLQueryItem(name: "path", value: "player:player/data"),
            URLQueryItem(name: "roles", value: "value")
        ]

        guard let url = components.url else {
            throw LyngdorfClientError.invalidHost
        }

        let (data, response) = try await session.data(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw LyngdorfClientError.invalidResponse
        }

        let payload = try JSONDecoder().decode([LyngdorfPlayerData].self, from: data)
        guard let first = payload.first else {
            throw LyngdorfClientError.emptyPayload
        }

        let state = PlaybackState(raw: first.state)
        guard state != .stopped else {
            return LyngdorfPollResult(state: .stopped, track: nil)
        }

        let meta = first.trackRoles?.mediaData?.metaData ?? first.mediaRoles?.mediaData?.metaData
        let title = (first.trackRoles?.title ?? first.mediaRoles?.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = (meta?.artist ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let album = (meta?.album ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let serviceID = meta?.serviceID ?? ""
        let deviceName = first.playId?.systemMemberId ?? "LYNGDORF"

        let artworkURL = resolveArtworkURL(
            rawIcon: first.trackRoles?.icon,
            host: trimmedHost,
            port: port
        )

        if title.isEmpty && artist.isEmpty && artworkURL == nil {
            return LyngdorfPollResult(state: state, track: nil)
        }

        let track = NowPlayingTrack(
            title: title,
            artist: artist,
            album: album,
            serviceID: serviceID,
            artworkURL: artworkURL,
            deviceName: deviceName
        )

        return LyngdorfPollResult(state: state, track: track)
    }

    func fetchArtworkData(from url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw LyngdorfClientError.invalidResponse
        }
        return data
    }

    private func resolveArtworkURL(rawIcon: String?, host: String, port: Int) -> URL? {
        guard let icon = rawIcon?.trimmingCharacters(in: .whitespacesAndNewlines),
              !icon.isEmpty,
              !icon.hasPrefix("skin:") else {
            return nil
        }

        if icon.hasPrefix("http://") || icon.hasPrefix("https://") {
            return URL(string: icon)
        }

        if icon.hasPrefix("/") {
            return URL(string: "http://\(host):\(port)\(icon)")
        }

        return URL(string: "http://\(host):\(port)/\(icon)")
    }
}
