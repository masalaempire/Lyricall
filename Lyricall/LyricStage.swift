import SwiftUI
import LyricCore

private struct Timing: TextAttribute { let word: LyricWord }

/// Keep native shaping, ligatures, wrapping and bidi layout. Only paint the elapsed
/// part of the current run at full brightness, in the direction of that run.
private struct Highlight: TextRenderer {
    let time: Double

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            for run in line {
                let fraction = run[Timing.self]?.word.fraction(at: time) ?? 1
                var base = context
                base.opacity = fraction == 1 ? 1 : 0.73
                base.draw(run)
                guard fraction > 0, fraction < 1 else { continue }
                let rect = run.typographicBounds.rect
                var lit = context
                let edge = run.layoutDirection == .rightToLeft ? rect.maxX - rect.width * fraction : rect.minX
                let mask = CGRect(x: edge, y: rect.minY - 4, width: rect.width * fraction, height: rect.height + 8)
                lit.clip(to: Path(mask))
                lit.draw(run)
            }
        }
    }
}

private struct Defocus: TextRenderer {
    var radius: Double
    var displayPadding: EdgeInsets {
        let margin = ceil(radius * 3)
        return EdgeInsets(top: margin, leading: margin, bottom: margin, trailing: margin)
    }
    var animatableData: Double {
        get { radius }
        set { radius = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        context.addFilter(.blur(radius: max(0, radius)))
        context.drawLayer { layer in
            for line in layout { layer.draw(line) }
        }
    }
}

private struct SungText: View {
    let line: LyricLine
    let clock: PlaybackClock
    let offset: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if line.words.isEmpty {
            Text(verbatim: line.text)
        } else {
            let words = line.words.reduce(Text("")) { text, part in
                let segment = Text(verbatim: part.text).customAttribute(Timing(word: part))
                return Text("\(text)\(segment)")
            }
            TimelineView(.animation(minimumInterval: reduceMotion ? 0.12 : 1/30, paused: clock.rate == 0)) { _ in
                words.textRenderer(Highlight(time: clock.time() + offset))
            }
            .accessibilityLabel(line.text)
        }
    }
}

struct LyricStage: View {
    let cue: LyricCue
    let prefs: Preferences

    private let ivory = Color(red: 1.0, green: 0.986, blue: 0.94)
    private let secondary = Color(red: 0.98, green: 0.975, blue: 0.953)

    var body: some View {
        Group {
            switch prefs.style {
            case .compact:
                VStack(alignment: .leading, spacing: prefs.lyricSpacing) {
                    if let line = cue.current { active(line) }
                    if let next = cue.next {
                        Text(verbatim: next.text)
                            .font(.system(size: prefs.nextFont, weight: .medium))
                            .foregroundStyle(secondary.opacity(0.75))
                    }
                }
            case .minimal:
                if let line = cue.current ?? cue.next { active(line) }
            case .immersive:
                expanded
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func active(_ line: LyricLine) -> some View {
        SungText(line: line, clock: cue.clock, offset: cue.offset)
            .font(.system(size: prefs.fontSize, weight: .semibold))
            .foregroundStyle(ivory)
    }

    private var expanded: some View {
        let center = max(0, cue.id.index)
        let radius = prefs.visibleLines / 2
        let range = max(0, center - radius)..<min(cue.lyrics.lines.count, center + radius + 1)
        return VStack(alignment: .leading, spacing: prefs.fontSize * 0.68) {
            ForEach(range, id: \.self) { i in
                let line = cue.lyrics.lines[i]
                if i == center, let current = cue.current {
                    active(current)
                } else if !line.text.isEmpty {
                    let distance = Double(abs(i - center))
                    Text(verbatim: line.text)
                        .font(.system(size: prefs.nextFont, weight: .medium))
                        .foregroundStyle(secondary.opacity(0.82 - distance * 0.12))
                        .textRenderer(Defocus(radius: distance * 0.8))
                }
            }
        }
    }
}
