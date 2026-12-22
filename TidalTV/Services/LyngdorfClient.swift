import Foundation

enum LyngdorfClientError: LocalizedError {
    case invalidHost
    case invalidResponse
    case emptyPayload
    case queueExpired

    var errorDescription: String? {
        switch self {
        case .invalidHost:
            return "Invalid Lyngdorf host or IP address."
        case .invalidResponse:
            return "Unexpected response from Lyngdorf TDAI-1120."
        case .emptyPayload:
            return "No player data returned."
        case .queueExpired:
            return "Event subscription expired; reconnecting."
        }
    }
}

struct LyngdorfPollResult {
    let state: PlaybackState
    let track: NowPlayingTrack?
}

enum LyngdorfEventOutcome {
    case noChange
    case updated(LyngdorfPollResult)
    case refreshRequired
}

final class LyngdorfClient {
    private let session: URLSession
    private let longPollSession: URLSession

    init() {
        let shortConfig = URLSessionConfiguration.default
        shortConfig.timeoutIntervalForRequest = 5
        shortConfig.timeoutIntervalForResource = 10
        shortConfig.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: shortConfig)

        let longConfig = URLSessionConfiguration.default
        longConfig.timeoutIntervalForRequest = 45
        longConfig.timeoutIntervalForResource = 50
        longConfig.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.longPollSession = URLSession(configuration: longConfig)
    }

    func fetchNowPlaying(host: String, port: Int = 8080) async throws -> LyngdorfPollResult {
        let trimmedHost = try validateHost(host)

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

        return buildPollResult(from: first, host: trimmedHost, port: port)
    }

    func subscribeToPlayerEvents(host: String, port: Int = 8080) async throws -> String {
        let trimmedHost = try validateHost(host)

        var components = URLComponents()
        components.scheme = "http"
        components.host = trimmedHost
        components.port = port
        components.path = "/api/event/modifyQueue"

        guard let url = components.url else {
            throw LyngdorfClientError.invalidHost
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(
            #"{"subscribe":[{"path":"player:player/data","type":"itemWithValue"}],"unsubscribe":[]}"#.utf8
        )

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw LyngdorfClientError.invalidResponse
        }

        let queueId = try JSONDecoder().decode(String.self, from: data)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !queueId.isEmpty else {
            throw LyngdorfClientError.invalidResponse
        }
        return queueId
    }

    func pollPlayerEvents(
        host: String,
        port: Int = 8080,
        queueId: String,
        timeoutSeconds: Int = 30
    ) async throws -> LyngdorfEventOutcome {
        let trimmedHost = try validateHost(host)

        var components = URLComponents()
        components.scheme = "http"
        components.host = trimmedHost
        components.port = port
        components.path = "/api/event/pollQueue"
        components.queryItems = [
            URLQueryItem(name: "queueId", value: queueId),
            URLQueryItem(name: "timeout", value: String(timeoutSeconds))
        ]

        guard let url = components.url else {
            throw LyngdorfClientError.invalidHost
        }

        let (data, response) = try await longPollSession.data(from: url)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw LyngdorfClientError.invalidResponse
        }

        if httpResponse.statusCode == 400 || httpResponse.statusCode == 404 {
            throw LyngdorfClientError.queueExpired
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            throw LyngdorfClientError.invalidResponse
        }

        let events = try JSONDecoder().decode([LyngdorfQueueEvent].self, from: data)
        guard !events.isEmpty else {
            return .noChange
        }

        // Use the most recent event carrying player data if present; otherwise trigger a fresh getData fetch.
        if let latestData = events.reversed().compactMap({ $0.playerData }).first {
            return .updated(buildPollResult(from: latestData, host: trimmedHost, port: port))
        }

        return .refreshRequired
    }

    func fetchArtworkData(from url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw LyngdorfClientError.invalidResponse
        }
        return data
    }

    private func validateHost(_ host: String) throws -> String {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw LyngdorfClientError.invalidHost
        }
        return trimmed
    }

    private func buildPollResult(from data: LyngdorfPlayerData, host: String, port: Int) -> LyngdorfPollResult {
        let state = PlaybackState(raw: data.state)
        guard state != .stopped else {
            return LyngdorfPollResult(state: .stopped, track: nil)
        }

        let meta = data.trackRoles?.mediaData?.metaData ?? data.mediaRoles?.mediaData?.metaData
        let title = (data.trackRoles?.title ?? data.mediaRoles?.title ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = (meta?.artist ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let album = (meta?.album ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let serviceID = meta?.serviceID ?? ""
        let deviceName = data.playId?.systemMemberId ?? "LYNGDORF"

        let artworkURL = resolveArtworkURL(
            rawIcon: data.trackRoles?.icon,
            host: host,
            port: port
        )

        if title.isEmpty && artist.isEmpty && artworkURL == nil {
            return LyngdorfPollResult(state: state, track: nil)
        }

        let resource = data.trackRoles?.mediaData?.resources?.first
            ?? data.mediaRoles?.mediaData?.resources?.first
        let quality: AudioQualityInfo? = resource.map {
            AudioQualityInfo(
                bitsPerSample: $0.bitsPerSample,
                sampleFrequency: $0.sampleFrequency,
                bitRate: $0.bitRate,
                codec: $0.codec
            )
        }

        let track = NowPlayingTrack(
            title: title,
            artist: artist,
            album: album,
            serviceID: serviceID,
            artworkURL: artworkURL,
            deviceName: deviceName,
            audioQuality: quality
        )

        return LyngdorfPollResult(state: state, track: track)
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
