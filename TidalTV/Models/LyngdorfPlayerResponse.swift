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
        let resources: [Resource]?
    }

    struct Resource: Decodable {
        let bitsPerSample: Int?
        let sampleFrequency: Int?
        let bitRate: Int?
        let nrAudioChannels: Int?
        let codec: String?
        let mimeType: String?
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

enum AudioQualityTier: Equatable {
    case hiRes
    case lossless
    case standard
}

struct AudioQualityInfo: Equatable {
    let bitsPerSample: Int?
    let sampleFrequency: Int?
    let bitRate: Int?
    let codec: String?

    var shortCodec: String? {
        guard let raw = codec?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let lower = raw.lowercased()
        if lower.contains("flac") { return "FLAC" }
        if lower.contains("alac") { return "ALAC" }
        if lower.contains("mqa") { return "MQA" }
        if lower.contains("dsd") { return "DSD" }
        if lower.contains("aac") || lower.contains("mp4a") { return "AAC" }
        if lower.contains("mp3") || lower.contains("mpeg") { return "MP3" }
        if lower.contains("wav") || lower.contains("pcm") || lower.contains("lpcm") { return "PCM" }
        if lower.contains("ogg") || lower.contains("vorbis") { return "OGG" }
        if lower.contains("opus") { return "OPUS" }
        if raw.count <= 6 { return raw.uppercased() }
        return nil
    }

    var isLosslessCodec: Bool {
        guard let shortCodec else { return false }
        return ["FLAC", "ALAC", "PCM", "DSD", "MQA"].contains(shortCodec)
    }

    var tier: AudioQualityTier {
        if let bits = bitsPerSample, bits >= 24 {
            return .hiRes
        }
        if let freq = sampleFrequency, freq > 48_000 {
            return .hiRes
        }
        if isLosslessCodec {
            return .lossless
        }
        return .standard
    }

    var displayText: String? {
        var parts: [String] = []

        if let bits = bitsPerSample, bits > 0 {
            parts.append("\(bits)-BIT")
        }

        if let freq = sampleFrequency, freq > 0 {
            if freq % 1000 == 0 {
                parts.append("\(freq / 1000)kHz")
            } else {
                parts.append(String(format: "%.1fkHz", Double(freq) / 1000.0))
            }
        } else if let rate = bitRate, rate > 0 {
            parts.append("\(rate / 1000)kbps")
        }

        if let shortCodec {
            parts.append(shortCodec)
        } else if parts.isEmpty, let rate = bitRate, rate > 0 {
            parts.append("\(rate / 1000)kbps")
        }

        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

struct NowPlayingTrack: Equatable {
    let title: String
    let artist: String
    let album: String
    let serviceID: String
    let artworkURL: URL?
    let deviceName: String
    let audioQuality: AudioQualityInfo?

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
