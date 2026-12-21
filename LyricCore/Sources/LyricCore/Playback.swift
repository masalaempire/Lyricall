import Foundation

public struct Track: Sendable, Hashable {
    public let title: String
    public let artist: String
    public let album: String
    public let duration: Int?

    public init(title: String, artist: String, album: String = "", duration: Int? = nil) {
        self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        self.artist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        self.album = album.trimmingCharacters(in: .whitespacesAndNewlines)
        self.duration = duration
    }

    // Browser players sometimes use "Artist - Title" and the channel name.
    var lookup: Track {
        var name = title.replacing(/(?i)\s*[\[(](?:official )?(?:music video|video|audio|lyrics?|lyric video|visualizer|hd|4k)[\])]\s*$/, with: "")
        var performer = artist.replacing(/(?i)\s*- Topic$/, with: "")
        if let split = name.firstMatch(of: /\s+[-–—]\s+/) {
            let prefix = String(name[..<split.range.lowerBound])
            if performer.isEmpty || prefix.matchKey == performer.matchKey || (album.isEmpty && name != title) {
                performer = prefix
                name = String(name[split.range.upperBound...])
            }
        }
        return Track(title: name, artist: performer, album: album, duration: duration)
    }
}

extension String {
    var matchKey: String {
        folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                locale: Locale(identifier: "en_US_POSIX")).filter { $0.isLetter || $0.isNumber }
    }
}

/// Convert the adapter's Unix timestamp to an anchor once, then follow a monotonic clock.
public struct PlaybackClock: Sendable, Equatable {
    public let position: Double
    public let uptime: Double
    public let rate: Double
    public let duration: Double?

    public init(position: Double, uptime: Double = ProcessInfo.processInfo.systemUptime,
                rate: Double = 1, duration: Double? = nil) {
        self.position = position
        self.uptime = uptime
        self.rate = rate
        self.duration = duration
    }

    public func time(at now: Double = ProcessInfo.processInfo.systemUptime) -> Double {
        min(duration ?? .infinity, max(0, position + (now - uptime) * rate))
    }
}

public struct NowPlaying: Sendable {
    public let track: Track
    public let source: String?
    public let artwork: Data?
    public let clock: PlaybackClock?
    public let playing: Bool

    public static func decode(_ data: Data, epoch: Double = Date().timeIntervalSince1970,
                              uptime: Double = ProcessInfo.processInfo.systemUptime) throws -> NowPlaying? {
        let frame = try JSONDecoder().decode(Frame.self, from: data)
        let p = frame.payload
        guard let title = p.title, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              p.isAdvertisement?.value != true else { return nil }
        let duration = p.durationMicros.map { $0 / 1e6 }.flatMap { $0 > 0 && $0 < 86400 ? $0 : nil }
        let playing = p.playing?.value ?? ((p.playbackRate ?? 0) > 0)
        let rate = playing ? (p.playbackRate.flatMap { $0 > 0 && $0 < 16 ? $0 : nil } ?? 1) : 0
        let clock = p.elapsedTimeMicros.map { elapsed in
            let age = p.timestampEpochMicros.map { epoch - $0 / 1e6 } ?? 0
            let correction = (0...86400).contains(age) ? age * rate : 0
            return PlaybackClock(position: elapsed / 1e6 + correction, uptime: uptime, rate: rate, duration: duration)
        }
        return NowPlaying(track: Track(title: title, artist: p.artist ?? "", album: p.album ?? "",
                                       duration: duration.map { Int($0.rounded()) }),
                          source: p.parentApplicationBundleIdentifier ?? p.bundleIdentifier,
                          artwork: p.artworkData.flatMap { Data(base64Encoded: $0) }, clock: clock, playing: playing)
    }

    private struct Frame: Decodable { let payload: Payload }
    private struct Payload: Decodable {
        let title, artist, album, bundleIdentifier, parentApplicationBundleIdentifier, artworkData: String?
        let durationMicros, elapsedTimeMicros, timestampEpochMicros, playbackRate: Double?
        let playing, isAdvertisement: Flag?
    }
    private struct Flag: Decodable {
        let value: Bool
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let flag = try? container.decode(Bool.self) { value = flag }
            else { value = try container.decode(Int.self) != 0 }
        }
    }
}
