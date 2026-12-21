import Foundation
import Yams

public struct LyricWord: Sendable, Hashable {
    public let text: String
    public let start: Double
    public let end: Double

    public func fraction(at time: Double) -> Double {
        min(1, max(0, (time - start) / max(0.001, end - start)))
    }
}

public struct LyricLine: Sendable, Equatable {
    public let text: String
    public let start: Double
    public let end: Double?
    public let words: [LyricWord]
}

public struct Lyrics: Sendable, Identifiable {
    public let id = UUID()
    public let lines: [LyricLine]
    public let wordSynced: Bool

    /// Empty timed lines mark musical breaks. No plain text is ever synthesized into timings.
    public init?(lrc: String?, lyricsfile: String? = nil) {
        let lrcLines = lrc.map(Self.parseLRC) ?? []
        let yamlLines = lyricsfile.flatMap { source -> [Cue]? in
            guard source.utf8.count < 1_000_000,
                  let file = try? YAMLDecoder().decode(LyricsFile.self, from: source) else { return nil }
            return file.lines
        } ?? []
        let useYAML = lrcLines.isEmpty || yamlLines.contains { $0.words?.isEmpty == false }
        let cues = (useYAML ? yamlLines : lrcLines).filter { (0...86_400_000).contains($0.start_ms) }
            .sorted { $0.start_ms < $1.start_ms }
        guard cues.contains(where: { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return nil
        }

        var result = [LyricLine]()
        for (index, cue) in cues.enumerated() {
            let start = seconds(cue.start_ms)
            let end = cue.end_ms.flatMap { $0 > cue.start_ms ? seconds($0) : nil }
            let next = index + 1 < cues.count ? seconds(cues[index + 1].start_ms) : nil
            let parts = cue.words ?? []
            var words = [LyricWord]()
            for (i, part) in parts.enumerated() where !part.text.isEmpty {
                let onset = seconds(part.start_ms)
                guard onset >= 0, onset >= (words.last?.start ?? 0) else {
                    words.removeAll()
                    break
                }
                let following = i + 1 < parts.count ? seconds(parts[i + 1].start_ms) : nil
                let inferredEnd = following ?? end ?? min(next ?? .infinity, onset + 0.6)
                let finish = part.end_ms.map(seconds) ?? inferredEnd
                words.append(LyricWord(text: part.text, start: onset, end: max(onset + 0.01, finish)))
            }
            let text = cue.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if words.map(\.text).joined().trimmingCharacters(in: .whitespacesAndNewlines) != text {
                words.removeAll()
            }
            result.append(LyricLine(text: text, start: start, end: end, words: words))
        }
        lines = result
        wordSynced = lines.contains { !$0.words.isEmpty }
    }

    /// Binary search also handles backward seeks and jumps across many lines.
    public func index(at time: Double) -> Int? {
        var low = 0, high = lines.count
        while low < high {
            let middle = (low + high) / 2
            if lines[middle].start <= time { low = middle + 1 }
            else { high = middle }
        }
        return low == 0 ? nil : low - 1
    }

    public func nextChange(after time: Double) -> Double? {
        guard let i = index(at: time) else { return lines.first?.start }
        let next = i + 1 < lines.count ? lines[i + 1].start : nil
        if let end = lines[i].end, end > time { return min(end, next ?? .infinity) }
        return next
    }

    private struct LyricsFile: Decodable { let lines: [Cue] }
    private struct Cue: Decodable {
        let text: String
        let start_ms: Int
        var end_ms: Int?
        var words: [Part]?
    }
    private struct Part: Decodable {
        let text: String
        let start_ms: Int
        var end_ms: Int?
    }

    private static func parseLRC(_ source: String) -> [Cue] {
        // LRC [offset:+100] makes the lyrics appear 100 ms sooner.
        let offset = source.firstMatch(of: /(?i)\[offset:\s*([+-]?\d+)\]/).flatMap { Int($0.1) } ?? 0
        let shift = min(3_600_000, max(-3_600_000, offset))
        var cues = [Cue]()
        for raw in source.split(whereSeparator: \.isNewline) {
            var remaining = raw.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\u{feff}")))[...]
            var starts = [Int]()
            while let match = remaining.prefixMatch(of: /\[(\d{1,3}:\d{1,2}(?:[\.:]\d+)?)\]\s*/),
                  let ms = milliseconds(match.1) {
                starts.append(max(0, ms - shift))
                remaining = remaining[match.range.upperBound...]
            }
            guard let first = starts.first else { continue }
            let tags = remaining.matches(of: /<(\d{1,3}:\d{1,2}(?:[\.:]\d+)?)>/)
            var parts = [Part]()
            var text = String(remaining)
            var end: Int?
            if let tag = tags.first {
                text = String(remaining[..<tag.range.lowerBound])
                for (i, tag) in tags.enumerated() {
                    guard let ms = milliseconds(tag.1) else { continue }
                    let until = i + 1 < tags.count ? tags[i + 1].range.lowerBound : remaining.endIndex
                    let part = String(remaining[tag.range.upperBound..<until])
                    text += part
                    if part.isEmpty { end = ms - shift }
                    else { parts.append(Part(text: part, start_ms: ms - shift)) }
                }
            }
            for start in starts {
                let delta = start - first
                cues.append(Cue(text: text, start_ms: start, end_ms: end.map { $0 + delta },
                                words: parts.map { Part(text: $0.text, start_ms: $0.start_ms + delta) }))
            }
        }
        return cues
    }

    private static func milliseconds(_ tag: Substring) -> Int? {
        let fields = tag.split(whereSeparator: { $0 == ":" || $0 == "." })
        guard fields.count >= 2, let minutes = Int(fields[0]), let seconds = Int(fields[1]),
              seconds < 60 else { return nil }
        let fraction = fields.count == 3 ? Int((fields[2] + "000").prefix(3)) ?? 0 : 0
        return (minutes * 60 + seconds) * 1000 + fraction
    }
}

private func seconds(_ milliseconds: Int) -> Double { Double(milliseconds) / 1000 }
