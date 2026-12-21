import Testing
import Foundation
@testable import LyricCore

@Test(.enabled(if: ProcessInfo.processInfo.environment["LYRICALL_LIVE_TEST"] == "1"))
func liveLookup() async throws {
    let client = LRCLIB()
    let words = try await client.lookup(Track(title: "Birds of a Feather", artist: "Tim Curry",
                                               album: "The Best Of Tim Curry", duration: 249))
    #expect(words.wordSynced)
    #expect(words.lines.count > 10)
    let lines = try await client.lookup(Track(title: "I Want to Live", artist: "Borislav Slavov",
                                               album: "Baldur's Gate 3 (Original Game Soundtrack)", duration: 233))
    #expect(lines.lines.count > 10)
}
