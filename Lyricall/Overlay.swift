import SwiftUI
import LyricCore

/// The same cue drives text, sizing and transition identity. Empty LRC timestamps
/// and gaps preview the next sung line without adding status text to the card.
struct LyricCue {
    struct ID: Hashable {
        let song: UUID
        let index: Int
        let resting: Bool
    }

    let lyrics: Lyrics
    let clock: PlaybackClock
    let offset: Double
    let id: ID
    let current: LyricLine?
    let next: LyricLine?

    init(lyrics: Lyrics, clock: PlaybackClock, offset: Double, time: Double) {
        self.lyrics = lyrics
        self.clock = clock
        self.offset = offset
        let index = lyrics.index(at: time) ?? -1
        let lines = lyrics.lines
        let candidate = index >= 0 ? lines[index] : nil
        let following = lines.dropFirst(index + 1).first { !$0.text.isEmpty }
        let ended = candidate?.end.map { $0 <= time && (following?.start ?? .infinity) - $0 > 1.3 } ?? false
        current = candidate?.text.isEmpty == false && !ended ? candidate : nil
        next = following
        id = ID(song: lyrics.id, index: index, resting: current == nil)
    }
}

@MainActor @Observable
final class CardDisplay {
    var cue: LyricCue?
    var width: CGFloat = 420
    var dragging = false
}

struct Overlay: View {
    let player: Player
    let display: CardDisplay
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let prefs = player.preferences
        ZStack {
            if let cue = display.cue {
                if prefs.style != .minimal {
                    CardBackground(preferences: prefs, artwork: player.artwork, moving: display.dragging)
                }
                // Keep the outgoing and incoming stages in the same stack
                // until SwiftUI has finished fading the old cue.
                ZStack(alignment: .leading) {
                    LyricStage(cue: cue, prefs: prefs)
                        .frame(width: max(1, display.width - 2 * prefs.horizontalInset), alignment: .leading)
                        .id(cue.id)
                        .transition(change)
                }
                .animation(.easeInOut(duration: reduceMotion ? 0.16 : 0.21), value: cue.id)
                .shadow(color: .black.opacity(prefs.style == .minimal ? 0.88 : 0.14),
                        radius: prefs.style == .minimal ? 4 : 1, y: 1)
                .padding(.horizontal, prefs.horizontalInset)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .leading)
                .clipped()
            }
        }
        .environment(\.colorScheme, .dark)
    }

    private var change: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .opacity.combined(with: .offset(y: 6)),
                           removal: .opacity.combined(with: .offset(y: -6)))
    }
}
