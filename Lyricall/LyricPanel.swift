import AppKit
import SwiftUI

/// An opaque album gradient keeps the contrast independent of the wallpaper.
struct CardBackground: View {
    let preferences: Preferences
    let artwork: Artwork
    let moving: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: preferences.cornerRadius, style: .continuous)
        let palette = preferences.artworkColors ? artwork : .fallback
        let ink = Color(red: 0.09, green: 0.10, blue: 0.12)
        let middle = palette.primary.mix(with: palette.secondary, by: 0.5)
        let fade: Animation? = reduceMotion ? nil : .easeInOut(duration: 0.45)

        shape.fill(LinearGradient(colors: [
            palette.primary.mix(with: ink, by: 0.36),
            middle.mix(with: ink, by: 0.64),
            palette.secondary.mix(with: ink, by: 0.36)
        ], startPoint: .topLeading, endPoint: .bottomTrailing))
        .animation(fade, value: palette.primary)
        .animation(fade, value: palette.secondary)
        .overlay(shape.fill(.black.opacity(preferences.shade * 0.55)))
        .overlay(shape.strokeBorder(.white.opacity(moving ? 0.80 : 0.15), lineWidth: moving ? 1.5 : 0.5))
        .allowsHitTesting(false)
    }
}

/// Drag anywhere on the unlocked panel without taking focus from the active app.
final class LyricPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    var beganMoving: (() -> Void)?
    var finishedMoving: ((_ moved: Bool) -> Void)?
    private var dragStart: (grab: NSPoint, origin: NSPoint)?
    var isDragging: Bool { dragStart != nil }

    func allowDragging(_ enabled: Bool) {
        if !enabled { finishDrag() }
        ignoresMouseEvents = !enabled
    }

    private func finishDrag() {
        guard let start = dragStart else { return }
        dragStart = nil
        finishedMoving?(frame.origin != start.origin)
    }

    override func sendEvent(_ event: NSEvent) {
        guard !ignoresMouseEvents else { return }
        switch event.type {
        case .leftMouseDown:
            dragStart = (event.locationInWindow, frame.origin)
            beganMoving?()
        case .leftMouseDragged:
            guard let dragStart else { return }
            let cursor = convertPoint(toScreen: event.locationInWindow)
            setFrameOrigin(NSPoint(x: cursor.x - dragStart.grab.x, y: cursor.y - dragStart.grab.y))
        case .leftMouseUp:
            finishDrag()
        default:
            super.sendEvent(event)
        }
    }
}
