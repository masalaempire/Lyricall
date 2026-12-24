#if DEBUG
import AppKit
import SwiftUI
import LyricCore

@MainActor
enum Diagnostics {
    static func run(in directory: URL) async throws {
        let environment = ProcessInfo.processInfo.environment
        if environment["LYRICALL_CHECK_CARDS"] == "1" {
            try await showCards(in: directory)
            return
        }
        if environment["LYRICALL_CHECK_WIDTH"] == "1" {
            try await checkWidth()
            return
        }
        // Listen for a snapshot locally. The checks below only use fixture
        // lyrics and never give the user's track metadata to a lookup.
        let monitor = MediaMonitor()
        var received = false
        monitor.onUpdate = { _ in received = true }
        defer { monitor.stop() }
        monitor.start()
        try checkBackground()
        try await playbackChecks(in: directory)
        try await checkWidth()
        guard received else { throw Check.failed("No Now Playing response") }
        print("Now Playing adapter responded")
    }

    enum Check: Error { case failed(String) }

    private static let example = Lyrics(lrc: """
        [00:00.00]Under the streetlights
        [00:03.00]The city starts to glow
        [00:06.00]<00:06.00>We <00:06.40>follow <00:07.14>the <00:07.38>river <00:07.87>all <00:08.24>the <00:08.70>way <00:09.20>home<00:09.80>
        [00:10.00]Through the blue of morning
        [00:13.00]All the windows on the hillside are beginning to glow
        [00:17.00]I can see them from the water
        """)!

    // A Lyricsfile cue can include an intentional break, even on a wide screen.
    private static let wrapped = Lyrics(lrc: nil, lyricsfile: """
        lines:
          - {text: "I watched the skyline fade\\ninto a sea of evergreens", start_ms: 0}
          - {text: "And heard the morning birds", start_ms: 5000}
        """)!

    private static let wide = Lyrics(lrc: """
        [00:00.00]We traced the winding river from the mountains to the sea, and every little town along the water lit a lamp so we could find our way back home beneath a sky of silver stars
        [00:04.00]Let them light the way
        """)!

    /// Send synthetic covers through the same local palette extractor as Now Playing.
    private static func cover(_ left: NSColor, _ right: NSColor) throws -> Artwork {
        let image = NSImage(size: NSSize(width: 90, height: 90), flipped: false) { rect in
            NSGradient(starting: left, ending: right)?.draw(in: rect, angle: 16)
            return true
        }
        guard let data = image.tiffRepresentation else { throw Check.failed("Missing cover") }
        let art = Artwork.extract(data)
        guard art.image != nil else { throw Check.failed("Album color extraction") }
        return art
    }

    private static func checkBackground() throws {
        let cover = try cover(.systemBlue, .systemPink)
        func sample(_ art: Artwork, colors: Bool, shade: Double) throws -> NSColor {
            var prefs = Preferences()
            prefs.artworkColors = colors
            prefs.shade = shade
            let view = CardBackground(preferences: prefs, artwork: art, moving: false)
                .frame(width: 420, height: 98)
            guard let image = ImageRenderer(content: view).cgImage else { throw Check.failed("Card render") }
            let bitmap = NSBitmapImageRep(cgImage: image)
            for x in [32, 210, 388] {
                guard bitmap.colorAt(x: x, y: 49)?.alphaComponent == 1 else {
                    throw Check.failed("Translucent card interior")
                }
            }
            guard let color = bitmap.colorAt(x: 32, y: 49)?.usingColorSpace(.sRGB) else {
                throw Check.failed("Card color")
            }
            return color
        }
        let light = try sample(cover, colors: true, shade: 0)
        let dark = try sample(cover, colors: true, shade: 1)
        let plain = try sample(cover, colors: false, shade: 0)
        let fallback = try sample(.fallback, colors: true, shade: 0)
        guard dark.brightnessComponent < light.brightnessComponent,
              plain == fallback, light != fallback else { throw Check.failed("Shade or album colors") }
        print("Opaque background, shade and album color fallback passed")
    }

    private static func showCards(in directory: URL) async throws {
        guard let screen = NSScreen.screens.first else { throw Check.failed("Display unavailable") }
        let defaults = UserDefaults(suiteName: "one.simonlm.Lyricall.CardChecks")!
        let player = Player(defaults: defaults)
        player.preferences = Preferences()
        player.positionLocked = true
        player.track = Track(title: "After the Rain", artist: "Lyricall")
        player.hidden = true
        player.playing = true
        player.lyrics = example
        player.clock = PlaybackClock(position: 1, rate: 0)
        let controller = OverlayController(player: player, defaults: defaults)
        controller.center()
        let panel = controller.panel
        let dusk = try cover(.systemBlue, .systemPink)
        let amber = try cover(.systemOrange, .systemRed)
        let page = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        let bounds = screen.visibleFrame
        let frame = CGRect(x: bounds.minX, y: bounds.minY,
                           width: bounds.width, height: min(400, bounds.height))
        page.isOpaque = true
        page.setFrame(frame, display: true)
        page.backgroundColor = .white
        page.level = .floating
        page.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: page.level.rawValue + 1)
        defer { panel.orderOut(nil); page.orderOut(nil) }
        for background in ["white", "dark"] {
            page.contentView = NSHostingView(rootView: Backdrop(dark: background == "dark", text: false)
                .frame(width: frame.width, height: frame.height))
            page.orderFrontRegardless()
            player.hidden = false
            for (name, time, art) in [("compact", 1.0, dusk),
                                      ("wrapped", 1.0, dusk), ("compact-long", 13.5, amber),
                                      ("word-sync", 7.6, amber), ("screen-width", 1.0, dusk),
                                      ("fallback", 1.0, .fallback), ("immersive", 7.6, dusk),
                                      ("tall", 7.6, .fallback), ("contrast", 7.6, dusk)] {
                if name == "contrast" {
                    guard background == "white" else { continue }
                    page.contentView = NSHostingView(rootView: Backdrop(dark: false, text: true)
                        .frame(width: frame.width, height: frame.height))
                }
                player.preferences.style = ["immersive", "tall"].contains(name) ? .immersive : .compact
                player.preferences.visibleLines = name == "tall" ? 7 : 3
                player.lyrics = name == "wrapped" ? wrapped : (name == "screen-width" ? wide : example)
                player.clock = PlaybackClock(position: time, rate: 0)
                player.artwork = art
                try await Task.sleep(for: .milliseconds(670))
                guard panel.isVisible, page.isVisible, frame.contains(panel.frame),
                      !panel.isKeyWindow, panel.ignoresMouseEvents else { throw Check.failed("Sample window") }
                let area = panel.frame.insetBy(dx: -50, dy: -28).integral.intersection(frame)
                guard frame.contains(area) else { throw Check.failed("Sample bounds") }
                // Render the same overlay with fixture data, without capturing the desktop.
                let sample = Overlay(player: player, display: controller.display)
                    .frame(width: panel.frame.width, height: panel.frame.height)
                    .shadow(color: .black.opacity(0.25), radius: 11, y: 4)
                    .frame(width: area.width, height: area.height)
                    .background(Backdrop(dark: background == "dark", text: name == "contrast"))
                let renderer = ImageRenderer(content: sample)
                let suffix = background == "white" && name != "contrast" ? "-white" : ""
                // Use the same 8-bit color space for both desktop backgrounds.
                guard let context = CGContext(data: nil, width: Int(area.width) * 2, height: Int(area.height) * 2,
                                              bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
                else { throw Check.failed("Card bitmap") }
                context.scaleBy(x: 2, y: 2)
                renderer.render(rasterizationScale: 2) { _, draw in draw(context) }
                guard let image = context.makeImage(),
                      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
                else { throw Check.failed("Card sample") }
                try png.write(to: directory.appendingPathComponent(name + suffix + ".png"))
                try await Task.sleep(for: .milliseconds(550))
            }
        }
        withExtendedLifetime(controller) {}
    }

    private static func playbackChecks(in directory: URL) async throws {
        let defaults = UserDefaults(suiteName: "one.simonlm.Lyricall.Checks")!
        let player = Player(defaults: defaults) { track, _ in
            if track.title == "Missing" { throw LookupError.noMatch }
            if track.title == "First" { try? await Task.sleep(for: .milliseconds(650)) }
            return Lyrics(lrc: "[00:01.00]\(track.title)\n[00:05.00]After")!
        }
        player.preferences = Preferences()
        player.positionLocked = false
        let controller = OverlayController(player: player, defaults: defaults)
        let panel = controller.panel
        defer { player.stop(); panel.orderOut(nil) }
        let first = try NowPlaying.decode(Data(#"{"payload":{"title":"First","playing":true,"elapsedTimeMicros":1000000}}"#.utf8))
        let next = try NowPlaying.decode(Data(#"{"payload":{"title":"Next","playing":false,"elapsedTimeMicros":1000000}}"#.utf8))
        let missing = try NowPlaying.decode(Data(#"{"payload":{"title":"Missing","playing":true,"elapsedTimeMicros":1000000}}"#.utf8))
        guard !panel.isVisible, player.status == "Waiting for music" else { throw Check.failed("Idle") }
        try await capture(Controls(player: player).background(.background), to: directory.appendingPathComponent("idle.png"))
        player.updatePlayback(first)
        try await Task.sleep(for: .milliseconds(440))
        player.offset = 1
        player.updatePlayback(next)
        try await Task.sleep(for: .milliseconds(780))
        guard player.lyrics?.lines.first?.text == "Next", player.offset == 0,
              player.status == "Waiting for music", !panel.isVisible else { throw Check.failed("Pause, offset or stale reply") }
        player.updatePlayback(missing)
        try await Task.sleep(for: .milliseconds(550))
        guard !panel.isVisible, player.status == "No synced lyrics" else { throw Check.failed("Unmatched track") }
        try await capture(Controls(player: player).background(.background), to: directory.appendingPathComponent("unmatched.png"))
        player.togglePreview()
        try await Task.sleep(for: .milliseconds(250))
        guard panel.isVisible, !panel.ignoresMouseEvents, panel.level == .floating,
              !panel.canBecomeKey, !panel.canBecomeMain, !panel.isKeyWindow,
              panel.styleMask.contains(.nonactivatingPanel) else { throw Check.failed("Nonactivating preview") }
        try await capture(Controls(player: player).background(.background), to: directory.appendingPathComponent("menu.png"))
        player.positionLocked = true
        try await capture(Controls(player: player).background(.background), to: directory.appendingPathComponent("locked.png"))
        player.preferences.style = .minimal
        try await Task.sleep(for: .milliseconds(100))
        guard !panel.hasShadow else { throw Check.failed("Minimal style") }
        player.preferences.style = .immersive
        try await Task.sleep(for: .milliseconds(120))
        guard panel.hasShadow, panel.ignoresMouseEvents else { throw Check.failed("Immersive style") }
        player.toggleVisibility()
        try await Task.sleep(for: .milliseconds(100))
        guard !panel.isVisible else { throw Check.failed("Hide lyrics") }
        player.toggleVisibility()
        try await Task.sleep(for: .milliseconds(100))
        guard panel.isVisible, panel.ignoresMouseEvents else { throw Check.failed("Show lyrics") }
        player.updatePlayback(first)
        guard player.previewing, player.track?.artist == "Lyricall" else { throw Check.failed("Preview isolation") }
        player.togglePreview()
        guard !player.previewing, player.track == first?.track else { throw Check.failed("End preview") }
        player.updatePlayback(nil)
        try await Task.sleep(for: .milliseconds(100))
        guard player.lyrics == nil, player.clock == nil, !panel.isVisible else { throw Check.failed("Stop playback") }
        print("Idle, pause, no match, stale replies, preview, hide/show and styles passed")
        withExtendedLifetime(controller) {}
    }

    private static func checkWidth() async throws {
        guard let screen = NSScreen.main else { throw Check.failed("Display unavailable") }
        let suite = "one.simonlm.Lyricall.WidthChecks." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let player = Player(defaults: defaults)
        player.preferences = Preferences()
        player.lyrics = example
        player.playing = true
        player.clock = PlaybackClock(position: 1, rate: 0)
        let controller = OverlayController(player: player, defaults: defaults)
        let panel = controller.panel
        controller.center()
        defer { panel.orderOut(nil) }
        let bounds = screen.visibleFrame.insetBy(dx: 12, dy: 8)
        let first = panel.frame
        guard abs(first.midX - bounds.midX) <= 1, first.width == min(bounds.width, 420),
              abs(first.minY - screen.visibleFrame.minY - 30) <= 1 else { throw Check.failed("Dock position") }
        player.clock = PlaybackClock(position: 13.5, rate: 0)
        try await Task.sleep(for: .milliseconds(340))
        guard panel.frame.width > first.width, panel.frame.height == first.height,
              abs(panel.frame.midX - first.midX) <= 1, panel.frame.minY == first.minY,
              bounds.contains(panel.frame) else { throw Check.failed("Horizontal growth") }
        print("Compact width", first.width, "stretched width", panel.frame.width)
        player.clock = PlaybackClock(position: 1, rate: 0)
        try await Task.sleep(for: .milliseconds(340))
        guard panel.frame == first else { throw Check.failed("Shrink") }
        guard !player.positionLocked, !panel.ignoresMouseEvents else { throw Check.failed("Default drag state") }
        // Deliver events directly to our own panel. Do not move the user's pointer.
        func send(_ type: NSEvent.EventType, dx: CGFloat = 0, dy: CGFloat = 0) throws {
            guard let event = NSEvent.mouseEvent(with: type, location: .init(x: 45 + dx, y: 24 + dy),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { throw Check.failed("Move event") }
            panel.sendEvent(event)
        }
        try send(.leftMouseDown)
        try send(.leftMouseDragged, dx: 20, dy: 25)
        try send(.leftMouseUp)
        guard panel.frame == first.offsetBy(dx: 20, dy: 25), !panel.isDragging,
              !panel.ignoresMouseEvents else { throw Check.failed("First direct drag") }
        try send(.leftMouseDown)
        try send(.leftMouseDragged, dx: bounds.maxX - panel.frame.maxX - 8, dy: bounds.midY - panel.frame.minY)
        let held = panel.frame
        player.clock = PlaybackClock(position: 13.5, rate: 0)
        try await Task.sleep(for: .milliseconds(100))
        guard panel.frame == held else { throw Check.failed("Resized during drag") }
        player.clock = PlaybackClock(position: 1, rate: 0)
        try await Task.sleep(for: .milliseconds(100))
        try send(.leftMouseUp)
        try await Task.sleep(for: .milliseconds(100))
        let moved = panel.frame
        guard !panel.isDragging, !panel.isKeyWindow, !panel.ignoresMouseEvents,
              abs(moved.maxX - bounds.maxX + 8) <= 1 else { throw Check.failed("Repeat drag") }
        player.positionLocked = true
        try await Task.sleep(for: .milliseconds(100))
        try send(.leftMouseDown)
        try send(.leftMouseDragged, dx: -55, dy: 30)
        try send(.leftMouseUp)
        guard panel.ignoresMouseEvents, !panel.isDragging, panel.frame == moved else { throw Check.failed("Locked drag") }
        let restored = Player(defaults: defaults)
        restored.lyrics = example
        restored.playing = true
        restored.clock = PlaybackClock(position: 1, rate: 0)
        let reopened = OverlayController(player: restored, defaults: defaults)
        guard restored.positionLocked, reopened.panel.ignoresMouseEvents, reopened.panel.frame == moved
        else { throw Check.failed("Restore lock and position") }
        reopened.panel.orderOut(nil)
        player.clock = PlaybackClock(position: 13.5, rate: 0)
        try await Task.sleep(for: .milliseconds(340))
        guard abs(panel.frame.maxX - bounds.maxX) < 1 else { throw Check.failed("Edge clamp") }
        player.clock = PlaybackClock(position: 1, rate: 0)
        try await Task.sleep(for: .milliseconds(340))
        guard panel.frame == moved else { throw Check.failed("Restore dragged position") }
        player.positionLocked = false
        try await Task.sleep(for: .milliseconds(100))
        try send(.leftMouseDown)
        try send(.leftMouseDragged, dx: -30, dy: 10)
        try send(.leftMouseUp)
        guard !panel.ignoresMouseEvents, panel.frame == moved.offsetBy(dx: -30, dy: 10),
              !Player(defaults: defaults).positionLocked else { throw Check.failed("Unlock and drag") }
        print("Direct drag, repeated drag, lock, unlock, click-through and position persistence passed")
        controller.center()
        player.offset = 5.5
        try await Task.sleep(for: .milliseconds(100))
        guard controller.display.cue?.current?.words.isEmpty == false else { throw Check.failed("Word timing offset") }
        player.offset = 0
        player.clock = PlaybackClock(position: 2.8)
        try await Task.sleep(for: .milliseconds(550))
        guard controller.display.cue?.id.index == 1 else { throw Check.failed("Automatic timed change") }
        player.lyrics = wrapped
        player.clock = PlaybackClock(position: 1, rate: 0)
        try await Task.sleep(for: .milliseconds(340))
        guard panel.frame.height > first.height, panel.frame.minY == first.minY else { throw Check.failed("Hard break") }
        player.lyrics = Lyrics(lrc: "[00:00.00]\(String(repeating: "Through the night ", count: 32))\n[00:08.00]Next")
        try await Task.sleep(for: .milliseconds(340))
        guard panel.frame.width == bounds.width, panel.frame.height > first.height,
              bounds.contains(panel.frame) else { throw Check.failed("Wrap at screen edge") }
        print("Stretch, anchoring, move/release, edge clamping, offset, seek, automatic advance and wrapping passed")
    }

    private static func capture<V: View>(_ view: V, to file: URL) async throws {
        let host = NSHostingView(rootView: view.padding(16).background(Color(red: 0.11, green: 0.13, blue: 0.15)))
        let window = NSPanel(contentRect: NSRect(origin: NSPoint(x: -12000, y: -12000), size: host.fittingSize),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(650))
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { throw CocoaError(.fileWriteUnknown) }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: file)
    }

    private struct Backdrop: View {
        let dark: Bool
        let text: Bool

        var body: some View {
            if dark {
                if let wallpaper = NSImage(contentsOfFile: "/System/Library/Desktop Pictures/Radial Sky Blue.heic") {
                    GeometryReader { area in
                        Image(nsImage: wallpaper).resizable().scaledToFill()
                            .frame(width: area.size.width, height: area.size.height, alignment: .center)
                            .clipped().overlay(.black.opacity(0.58))
                    }
                } else {
                    LinearGradient(colors: [.black, .indigo.opacity(0.7), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            } else if text {
                Color.white.overlay(alignment: .bottom) {
                    Text("""
                    The river follows the edge of the city, passing below the bridges and winding down to the coast. The last light of the day settles over the water.

                    From our window the rooftops look like a row of old books. There is still a little light on the horizon. Across the river, shop windows flicker on, one by one.
                    """)
                    .font(.system(size: 15)).lineSpacing(8).foregroundStyle(.black.opacity(0.85))
                    .frame(width: 630).padding(.bottom, 26)
                }
            } else {
                Color.white
            }
        }
    }
}
#endif
