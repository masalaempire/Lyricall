import AppKit
import SwiftUI

@main
struct LyricallApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra("Lyricall", systemImage: "quote.bubble.fill") {
            Controls(player: delegate.player)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let player = Player()
    private var overlay: OverlayController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        #if DEBUG
        if let directory = ProcessInfo.processInfo.environment["LYRICALL_DIAGNOSTICS"] {
            Task {
                do { try await Diagnostics.run(in: URL(filePath: directory)) }
                catch { print("Diagnostics failed:", error); exit(1) }
                NSApp.terminate(nil)
            }
            return
        }
        #endif
        overlay = OverlayController(player: player)
        player.centerPanel = { [weak self] in self?.overlay?.center() }
        player.start()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    @objc private func wake() { player.start() }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        overlay?.checkPosition()
    }

    func applicationWillTerminate(_ notification: Notification) { player.stop() }
}

@MainActor
final class OverlayController: NSObject, NSWindowDelegate {
    let panel = LyricPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
    let display = CardDisplay()
    private let player: Player
    private let defaults: UserDefaults
    private let positionKey = "cardBottomCenter"
    private var anchor: NSPoint = .zero
    private var repositioning = false
    private var resize: Task<Void, Never>?
    private var boundary: Task<Void, Never>?
    private var target: NSRect?
    private var measuredPreferences: Preferences?

    init(player: Player, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.player = player
        super.init()
        panel.title = "Lyricall"
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        panel.backgroundColor = .clear
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.isOpaque = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        let host = NSHostingView(rootView: Overlay(player: player, display: display))
        host.sizingOptions = []
        panel.contentView = host
        panel.delegate = self
        panel.finishedMoving = { [weak self] in
            guard let self else { return }
            player.moving = false
            savePosition()
        }
        if let value = defaults.string(forKey: positionKey) {
            anchor = NSPointFromString(value)
        } else if let screen = NSScreen.main {
            anchor = Self.defaultAnchor(on: screen)
        }
        observePlayer()
    }

    private func observePlayer() {
        // Register only player inputs. The animated frame and the word renderer
        // must never trigger another lookup or reschedule the next line.
        withObservationTracking {
            _ = (player.panelVisible, player.moving, player.preferences, player.lyrics,
                 player.clock, player.offset)
        } onChange: { [weak self] in
            Task { @MainActor in self?.observePlayer() }
        }
        render()
    }

    private func render() {
        boundary?.cancel()
        guard player.panelVisible, let lyrics = player.lyrics, let clock = player.clock else {
            hide()
            return
        }
        let time = clock.time() + player.offset
        let cue = LyricCue(lyrics: lyrics, clock: clock, offset: player.offset, time: time)
        guard cue.current != nil || cue.next != nil else { hide(); return }
        let changed = display.cue?.id != cue.id
        display.cue = cue
        let enteredMoveMode = player.moving && panel.ignoresMouseEvents
        panel.allowDragging(player.moving)
        panel.hasShadow = player.preferences.style != .minimal
        if enteredMoveMode {
            resize?.cancel()
            target = nil
        }
        // Clock corrections and word updates don't change text metrics.
        if !panel.isDragging, changed || measuredPreferences != player.preferences || target == nil {
            position(cue, animated: changed && panel.isVisible)
        }
        if !panel.isVisible { panel.orderFrontRegardless() }

        // The overlay sleeps between cue boundaries. Seeks, pauses and timing
        // adjustments interrupt the sleep through observation above.
        guard clock.rate > 0, let next = lyrics.nextChange(after: time),
              next <= (clock.duration ?? .infinity) + player.offset else { return }
        let delay = (next - clock.time() - player.offset) / clock.rate
        boundary = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(0.015, delay))) }
            catch { return }
            self?.render()
        }
    }

    private func hide() {
        resize?.cancel()
        target = nil
        if panel.isVisible { panel.orderOut(nil) }
        display.cue = nil
        panel.allowDragging(false)
        if player.moving { player.moving = false }
    }

    private static func defaultAnchor(on screen: NSScreen) -> NSPoint {
        NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.minY + 30)
    }

    func center() {
        guard let screen = NSScreen.main else { return }
        anchor = Self.defaultAnchor(on: screen)
        defaults.set(NSStringFromPoint(anchor), forKey: positionKey)
        checkPosition()
    }

    func checkPosition() {
        if let cue = display.cue { position(cue, animated: false) }
    }

    private func measure(_ cue: LyricCue, in bounds: NSRect) -> NSSize {
        let prefs = player.preferences
        var width = CGFloat(prefs.width)
        if prefs.style == .compact {
            // Keep both lines at their intended type size. Honor explicit lyric
            // breaks and allow soft wrapping only at the edge of the display.
            func naturalWidth(_ text: String?, font: NSFont) -> CGFloat {
                text?.components(separatedBy: .newlines).map {
                    ($0 as NSString).size(withAttributes: [.font: font]).width
                }.max() ?? 0
            }
            let current = naturalWidth(cue.current?.text, font: .systemFont(ofSize: prefs.fontSize, weight: .semibold))
            let next = naturalWidth(cue.next?.text, font: .systemFont(ofSize: prefs.nextFont, weight: .medium))
            width = max(width, ceil(max(current, next) + 2 * prefs.horizontalInset + 4))
        }
        width = min(bounds.width, width)
        let proposal = CGSize(width: width - 2 * prefs.horizontalInset, height: bounds.height)
        let content = NSHostingController(rootView: LyricStage(cue: cue, prefs: prefs))
        let height = ceil(content.sizeThatFits(in: proposal).height + 2 * prefs.verticalInset)
        return NSSize(width: width, height: min(bounds.height, height))
    }

    private func position(_ cue: LyricCue, animated: Bool) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(anchor) }) else {
            if NSScreen.main != nil { center() }
            return
        }
        let bounds = screen.visibleFrame.insetBy(dx: 12, dy: 8)
        let size = measure(cue, in: bounds)
        measuredPreferences = player.preferences
        display.width = size.width
        let x = min(max(bounds.minX, anchor.x - size.width / 2), bounds.maxX - size.width)
        let y = min(max(bounds.minY, anchor.y), bounds.maxY - size.height)
        let end = NSRect(x: x.rounded(), y: y.rounded(), width: size.width, height: size.height)
        guard end != target else { return }
        target = end
        resize?.cancel()
        let start = panel.frame
        guard animated, !player.moving, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            setFrame(end)
            return
        }

        // Keep the bottom center pinned while both dimensions settle. A seek
        // can interrupt this and resume from the on-screen frame.
        resize = Task { [weak self] in
            let began = CACurrentMediaTime()
            while !Task.isCancelled {
                let t = min(1, (CACurrentMediaTime() - began) / 0.22)
                if t >= 1 { self?.setFrame(end); return }
                let ease = 1 - pow(1 - t, 3)
                let frame = NSRect(x: start.minX + (end.minX - start.minX) * ease,
                                   y: start.minY + (end.minY - start.minY) * ease,
                                   width: start.width + (end.width - start.width) * ease,
                                   height: start.height + (end.height - start.height) * ease)
                self?.setFrame(frame.integral)
                do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
            }
        }
    }

    private func setFrame(_ frame: NSRect) {
        guard panel.frame != frame else { return }
        repositioning = true
        panel.setFrame(frame, display: true)
        panel.invalidateShadow()
        repositioning = false
    }

    func windowDidMove(_ notification: Notification) {
        guard player.moving, !repositioning else { return }
        resize?.cancel()
        target = nil
        anchor = NSPoint(x: panel.frame.midX, y: panel.frame.minY)
    }

    private func savePosition() {
        anchor = NSPoint(x: panel.frame.midX, y: panel.frame.minY)
        defaults.set(NSStringFromPoint(anchor), forKey: positionKey)
        checkPosition()
    }
}
