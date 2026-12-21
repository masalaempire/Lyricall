import AppKit
import SwiftUI

/// One native glass surface. The colored light sits inside its silhouette,
/// leaving WindowServer's backdrop and edge optics at full opacity.
struct GlassPanel: View {
    let preferences: Preferences
    let artwork: Artwork
    let moving: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: preferences.cornerRadius, style: .continuous)
        let palette = preferences.artworkColors ? artwork : .fallback
        let glow = palette.primary.mix(with: .white, by: 0.17)
        ZStack {
            if reduceTransparency {
                shape.fill(Color(white: 0.16))
            } else {
                Color.clear.glassEffect(.clear.tint(palette.secondary.opacity(0.32)), in: shape)
            }
            GeometryReader { area in
                ZStack {
                    Color.black.opacity(0.46)
                    RadialGradient(colors: [palette.secondary.opacity(0.76), .clear],
                                   center: UnitPoint(x: 0.88, y: 1.5),
                                   startRadius: 0, endRadius: area.size.width * 0.51)
                    RadialGradient(colors: [glow.opacity(0.74), palette.primary.opacity(0.46), .clear],
                                   center: UnitPoint(x: 0.02, y: -0.15),
                                   startRadius: 0, endRadius: area.size.width * 0.52)
                    Color.black.opacity(preferences.shade * 0.48)
                }
            }
            .clipShape(shape)
            shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(moving ? 0.90 : 0.45), .white.opacity(0.04),
                                        .white.opacity(moving ? 0.80 : 0.24)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: moving ? 1.5 : 0.5
            )
        }
        .animation(.easeInOut(duration: 0.45), value: palette.primary)
        .animation(.easeInOut(duration: 0.45), value: palette.secondary)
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
