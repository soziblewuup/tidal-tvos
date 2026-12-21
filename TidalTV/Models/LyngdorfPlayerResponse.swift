import Foundation

struct LyngdorfPlayerData: Decodable {
    let state: String?
    let playId: PlayId?
    let trackRoles: TrackRoles?
    let mediaRoles: MediaRoles?
    let status: PlaybackStatus?

    struct PlayId: Decodable {
        let systemMemberId: String?
        let timestamp: Int64?
    }

    struct TrackRoles: Decodable {
        let title: String?
        let icon: String?
        let mediaData: MediaData?
    }

    struct MediaRoles: Decodable {
        let title: String?
        let icon: String?
        let mediaData: MediaData?
    }

    struct MediaData: Decodable {
        let metaData: MetaData?
    }

    struct MetaData: Decodable {
        let artist: String?
        let album: String?
        let serviceID: String?
        let playLogicPath: String?
        let live: Bool?
    }

    struct PlaybackStatus: Decodable {
        let duration: Int?
    }
}

struct LyngdorfQueueEvent: Decodable {
    let path: String?
    let itemType: String?
    let itemValue: LyngdorfPlayerData?
    let value: LyngdorfPlayerData?

    var playerData: LyngdorfPlayerData? {
        itemValue ?? value
    }

    private enum CodingKeys: String, CodingKey {
        case path
        case itemType
        case itemValue
        case value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.path = try? container.decodeIfPresent(String.self, forKey: .path)
        self.itemType = try? container.decodeIfPresent(String.self, forKey: .itemType)
        self.itemValue = try? container.decodeIfPresent(LyngdorfPlayerData.self, forKey: .itemValue)
        self.value = try? container.decodeIfPresent(LyngdorfPlayerData.self, forKey: .value)
    }
}

enum PlaybackState: Equatable {
    case playing
    case paused
    case transitioning
    case stopped

    init(raw: String?) {
        switch raw?.lowercased() {
        case "playing":
            self = .playing
        case "paused":
            self = .paused
        case "transitioning", "buffering":
            self = .transitioning
        default:
            self = .stopped
        }
    }
}

struct NowPlayingTrack: Equatable {
    let title: String
    let artist: String
    let album: String
    let serviceID: String
    let artworkURL: URL?
    let deviceName: String

    var subtitle: String {
        switch (artist.isEmpty, album.isEmpty) {
        case (false, false):
            return "\(artist) - \(album)"
        case (false, true):
            return artist
        case (true, false):
            return album
        case (true, true):
            return ""
        }
    }

    var isTidal: Bool {
        serviceID.lowercased().contains("tidal")
    }

    var displayServiceName: String {
        let lower = serviceID.lowercased()
        if lower.contains("tidal") { return "TIDAL" }
        if lower.contains("spotify") { return "SPOTIFY" }
        if lower.contains("airplay") { return "AIRPLAY" }
        if lower.contains("roon") { return "ROON" }
        if lower.contains("googlecast") || lower.contains("chromecast") { return "CHROMECAST" }
        if lower.contains("upnp") || lower.contains("dlna") { return "UPNP" }
        if lower.contains("radio") || lower.contains("vtuner") { return "RADIO" }
        return serviceID.isEmpty ? "STREAMING" : serviceID.uppercased()
    }
}
