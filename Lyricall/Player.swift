import SwiftUI
import LyricCore

enum Style: String, Codable, CaseIterable, Identifiable {
    case compact, immersive, minimal
    var id: Self { self }
}

struct Preferences: Codable, Equatable {
    var style = Style.compact
    var width = 420.0
    var fontSize = 24.0
    var shade = 0.46
    var visibleLines = 3
    var artworkColors = true

    var nextFont: CGFloat { (fontSize * 0.76).rounded() }
    var horizontalInset: CGFloat { style == .immersive ? 30 : 24 }
    var verticalInset: CGFloat { 20 }
    var lyricSpacing: CGFloat { 9 }
    var cornerRadius: CGFloat { style == .immersive ? 26 : 21 }
}

@Observable @MainActor
final class Player {
    var preferences: Preferences {
        didSet { defaults.set(try? JSONEncoder().encode(preferences), forKey: "lyricCard") }
    }
    var hidden = false
    var previewing = false
    var offset = 0.0
    var track: Track?
    var source: String?
    var artwork = Artwork.fallback
    var clock: PlaybackClock?
    var lyrics: Lyrics?
    var positionLocked: Bool {
        didSet { defaults.set(positionLocked, forKey: "positionLocked") }
    }
    var message = "Waiting for music"
    var playing = false
    var disconnected = false
    var centerPanel: () -> Void = {}

    private let defaults: UserDefaults
    private let monitor = MediaMonitor()
    typealias Lookup = @Sendable (Track, Bool) async throws -> Lyrics
    private let lookup: Lookup
    private var lookupTask: Task<Void, Never>?
    private var artTask: Task<Void, Never>?
    private var demoTask: Task<Void, Never>?
    private var lastEvent: NowPlaying?
    private var lastArtwork: Data?

    init(defaults: UserDefaults = .standard, lookup: Lookup? = nil) {
        let client = LRCLIB()
        self.lookup = lookup ?? { track, refresh in try await client.lookup(track, refresh: refresh) }
        self.defaults = defaults
        positionLocked = defaults.bool(forKey: "positionLocked")
        preferences = defaults.data(forKey: "lyricCard").flatMap {
            try? JSONDecoder().decode(Preferences.self, from: $0)
        } ?? Preferences()
    }

    var panelVisible: Bool {
        !hidden && playing && clock != nil && lyrics != nil
    }

    func toggleVisibility() {
        hidden.toggle()
    }

    var status: String {
        if previewing { return "Preview" }
        if disconnected { return "Reconnecting to Now Playing" }
        if !playing { return "Waiting for music" }
        if let lyrics { return lyrics.wordSynced ? "Word sync" : "Line sync" }
        return message
    }

    func start() {
        monitor.onUpdate = { [weak self] update in
            guard let self else { return }
            updatePlayback(update)
        }
        monitor.onFailure = { [weak self] in
            guard let self else { return }
            disconnected = true
            lastEvent = nil
            if !previewing { receive(nil) }
        }
        monitor.start()
    }

    func stop() {
        monitor.stop()
        lookupTask?.cancel()
        artTask?.cancel()
        demoTask?.cancel()
    }

    func refresh() {
        if previewing { return }
        if disconnected || track == nil || clock == nil { monitor.start() }
        else if let track { fetch(track, refresh: true) }
    }

    func updatePlayback(_ event: NowPlaying?) {
        disconnected = false
        lastEvent = event
        if !previewing { receive(event) }
    }

    private func receive(_ event: NowPlaying?) {
        let hadClock = clock != nil
        let changed = track != event?.track || source != event?.source
        if changed {
            lookupTask?.cancel()
            lyrics = nil
            offset = 0
        }
        track = event?.track
        source = event?.source
        playing = event?.playing ?? false
        clock = event?.clock
        if event?.artwork != lastArtwork || changed {
            artTask?.cancel()
            lastArtwork = event?.artwork
            if let data = lastArtwork {
                artTask = Task {
                    let palette = await Task.detached(priority: .utility) { Artwork.extract(data) }.value
                    if !Task.isCancelled { artwork = palette }
                }
            } else { artwork = .fallback }
        }
        guard let event else {
            message = disconnected ? "Reconnecting to Now Playing" : "Waiting for music"
            return
        }
        guard clock != nil else {
            lookupTask?.cancel()
            lyrics = nil
            message = "Player timing unavailable"
            return
        }
        if changed || !hadClock { fetch(event.track) }
    }

    private func fetch(_ track: Track, refresh: Bool = false) {
        lookupTask?.cancel()
        message = "Finding synced lyrics…"
        lookupTask = Task {
            do {
                if !refresh { try await Task.sleep(for: .milliseconds(380)) }
                let result = try await lookup(track, refresh)
                try Task.checkCancellation()
                lyrics = result
            } catch {
                guard !Task.isCancelled else { return }
                switch error {
                case LookupError.noMatch: message = "No synced lyrics"
                case LookupError.instrumental: message = "Instrumental"
                case LookupError.missingArtist: message = "Artist unavailable"
                case LookupError.serviceBusy: message = "LRCLIB is busy"
                case is URLError: message = "Can’t reach LRCLIB"
                default: message = "Lyrics unavailable"
                }
            }
        }
    }

    func togglePreview() {
        demoTask?.cancel()
        previewing.toggle()
        if !previewing {
            track = nil
            lyrics = nil
            receive(lastEvent)
            return
        }
        hidden = false
        lookupTask?.cancel()
        artTask?.cancel()
        lastArtwork = nil
        artwork = .fallback
        source = nil
        track = Track(title: "After the Rain", artist: "Lyricall")
        offset = 0
        playing = true
        lyrics = Self.previewLyrics
        clock = PlaybackClock(position: 0)
        demoTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(20)) } catch { return }
                self?.clock = PlaybackClock(position: 0)
            }
        }
    }

    static let previewLyrics = Lyrics(lrc: """
    [00:00.00]<00:00.00>Under <00:00.60>the <00:01.00>streetlights<00:02.65>
    [00:03.00]<00:03.00>The <00:03.32>city <00:04.00>starts <00:04.68>to <00:05.10>glow<00:06.40>
    [00:06.70]<00:06.70>We <00:07.18>follow <00:07.75>the <00:08.05>river <00:08.62>all <00:08.95>the <00:09.18>way <00:09.56>home<00:10.00>
    [00:10.40]<00:10.40>Through <00:10.98>the <00:11.26>blue <00:12.00>of <00:12.36>morning<00:13.88>
    [00:14.00]<00:14.00>Every <00:14.90>drop <00:15.42>of <00:15.80>rain<00:16.70>
    [00:17.00]<00:17.00>Catches <00:17.76>the <00:18.20>light<00:19.98>
    """)
}
