import Foundation

public enum LookupError: Error, Equatable {
    case noMatch, missingArtist, instrumental, serviceBusy, invalidResponse
}

struct Record: Decodable {
    let trackName, artistName: String
    let albumName: String?
    let duration: Double?
    let instrumental, hasWordSync: Bool?
    let syncedLyrics, lyricsfile: String?

    func lyrics() -> Lyrics? {
        guard instrumental != true else { return nil }
        let yaml = hasWordSync == false && syncedLyrics?.isEmpty == false ? nil : lyricsfile
        return Lyrics(lrc: syncedLyrics, lyricsfile: yaml)
    }

    func score(for track: Track) -> Int? {
        guard trackName.matchKey == track.title.matchKey,
              artistName.matchKey == track.artist.matchKey else { return nil }
        let difference = abs((duration ?? 0) - Double(track.duration ?? 0))
        if track.duration != nil, duration != nil, difference > 3 { return nil }
        var score = hasWordSync == true ? 10 : 0
        if !track.album.isEmpty && albumName?.matchKey == track.album.matchKey { score += 5 }
        if difference < 1 { score += 2 }
        return score
    }
}

public actor LRCLIB {
    private let session: URLSession
    private var retryAfter = Date.distantPast
    private var cache: [(Track, Lyrics)] = []

    public init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 20
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        session = URLSession(configuration: configuration)
    }

    public func lookup(_ original: Track, refresh: Bool = false) async throws -> Lyrics {
        let track = original.lookup
        guard !track.artist.isEmpty else { throw LookupError.missingArtist }
        guard !track.title.isEmpty else { throw LookupError.noMatch }
        if !refresh, let cached = cache.first(where: { $0.0 == track }) { return cached.1 }
        var params = [URLQueryItem(name: "track_name", value: track.title),
                      URLQueryItem(name: "artist_name", value: track.artist)]
        let search = params
        if !track.album.isEmpty { params.append(.init(name: "album_name", value: track.album)) }
        if let duration = track.duration, (1...3600).contains(duration) {
            params.append(.init(name: "duration", value: String(duration)))
        }
        var found: Lyrics?
        var instrumental = false
        if let data = try await request("get", params) {
            let exact = try JSONDecoder().decode(Record.self, from: data)
            instrumental = exact.instrumental == true
            found = exact.lyrics()
        }
        // Another release may have a synchronized contribution even if the exact one is plain.
        if found == nil, let data = try await request("search", search) {
            let matches = try JSONDecoder().decode([Record].self, from: data)
            let ordered = matches.compactMap { record in
                record.score(for: track).map { (score: $0, record: record) }
            }.sorted { $0.score > $1.score }
            for match in ordered {
                try Task.checkCancellation()
                if let timed = match.record.lyrics() { found = timed; break }
            }
        }
        try Task.checkCancellation()
        guard let found else { throw instrumental ? LookupError.instrumental : LookupError.noMatch }
        cache.removeAll { $0.0 == track }
        cache.insert((track, found), at: 0)
        if cache.count > 32 { cache.removeLast() }
        return found
    }

    private func request(_ path: String, _ query: [URLQueryItem]) async throws -> Data? {
        try Task.checkCancellation()
        guard Date() >= retryAfter else { throw LookupError.serviceBusy }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "lrclib.net"
        components.path = "/api/" + path
        components.queryItems = query
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw LookupError.invalidResponse }
        var request = URLRequest(url: url)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let agent = "Lyricall" + (version.map { " v\($0)" } ?? "")
        request.setValue("\(agent) (https://lyricall.simonlm.one)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw LookupError.invalidResponse }
        switch http.statusCode {
        case 404: return nil
        case 429, 503:
            let seconds = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 30
            retryAfter = Date().addingTimeInterval(seconds)
            throw LookupError.serviceBusy
        case 200 where http.mimeType == "application/json" && body.count < 12_000_000:
            return body
        default: throw LookupError.invalidResponse
        }
    }
}
