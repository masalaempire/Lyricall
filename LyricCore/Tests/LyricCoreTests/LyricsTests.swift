import Testing
@testable import LyricCore

@Test func rejectsPlainText() {
    #expect(Lyrics(lrc: "unmatched text") == nil)
    #expect(Lyrics(lrc: "[ar:Test]\n[00:12.03]") == nil)
}

@Test func repeatedTagsAndOffset() throws {
    let song = try #require(Lyrics(lrc: """
    [ar:Ignored]
    [00:15.12]Second
    [00:03.1][01:02.345]First
    [00:19.50]
    [offset:+100]
    """))
    #expect(song.lines.map(\.start) == [3, 15.02, 19.4, 62.245])
    #expect(song.index(at: 2.99) == nil)
    #expect(song.index(at: 3) == 0)
    #expect(song.index(at: 63) == 3)
    #expect(song.index(at: 15.1) == 1)
    #expect(song.lines[2].text.isEmpty)
    #expect(song.nextChange(after: 3) == 15.02)
    #expect(song.nextChange(after: 63) == nil)
    #expect(!song.wordSynced)
}

@Test func realWordBoundaries() throws {
    let yaml = """
    version: '1.0'
    lines:
    - text: 'First light'
      start_ms: 1200
      end_ms: 3000
      words:
      - text: 'First '
        start_ms: 1200
      - text: light
        start_ms: 1800
        end_ms: 2700
    - text: '明天'
      start_ms: 5000
      words:
      - {text: 明, start_ms: 5000}
      - {text: 天, start_ms: 5300}
    - text: 'End'
      start_ms: 6000
    """
    let song = try #require(Lyrics(lrc: "[00:01.2]First light", lyricsfile: yaml))
    #expect(song.wordSynced)
    #expect(song.lines.count == 3)
    let first = try #require(song.lines.first?.words.first)
    #expect(first.text == "First ")
    #expect(first.end == 1.8)
    #expect(abs(first.fraction(at: 1.5) - 0.5) < 0.001)
    #expect(first.fraction(at: 0) == 0)
    #expect(first.fraction(at: 2) == 1)
    #expect(song.lines[0].words.last?.end == 2.7)
    #expect(song.lines[1].words.count == 2)
    #expect(song.lines[2].words.isEmpty)
    #expect(song.nextChange(after: 1.5) == 3)
    #expect(song.nextChange(after: 3) == 5)
}

@Test func enhancedLRC() throws {
    let song = try #require(Lyrics(lrc: "[00:02.0][00:06.0]<00:02.00>Green <00:02.50>light<00:03.00>"))
    #expect(song.lines.map(\.text) == ["Green light", "Green light"])
    #expect(song.wordSynced)
    #expect(song.lines[1].words.last?.start == 6.5)
    #expect(song.lines[1].words.last?.end == 7)
}

@Test func malformedWordsFallBackToLines() throws {
    let fallback = try #require(Lyrics(lrc: "[0:03]Safe", lyricsfile: "lines: ["))
    #expect(fallback.lines.first?.text == "Safe")
    let bad = try #require(Lyrics(lrc: nil, lyricsfile: """
    lines:
      - {text: Hello, start_ms: 500, words: [{text: Missing, start_ms: 500}]}
    """))
    #expect(!bad.wordSynced)
    #expect(bad.lines.first?.text == "Hello")
}
