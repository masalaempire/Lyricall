import Foundation
import Testing
@testable import LyricCore

private func decode(_ payload: String) throws -> NowPlaying? {
    try NowPlaying.decode(Data("{\"type\":\"data\",\"payload\":{\(payload)}}".utf8), epoch: 1000, uptime: 30)
}

@Test func followsPlaybackRateAndSeeks() throws {
    let playing = try #require(try decode("""
    "title":"Example","artist":"B","playing":true,"playbackRate":1.5,
    "durationMicros":120000000,"elapsedTimeMicros":57000000,"timestampEpochMicros":998000000,
    "artworkData":"AAE=","bundleIdentifier":"com.example.player"
    """))
    #expect(playing.artwork == Data([0, 1]))
    #expect(playing.clock?.time(at: 30) == 60)
    #expect(playing.clock?.time(at: 32) == 63)
    #expect(playing.clock?.time(at: 130) == 120)
    let paused = try #require(try decode("""
    "title":"Example","playing":0,"playbackRate":1.5,"elapsedTimeMicros":4000000,"timestampEpochMicros":998000000
    """))
    #expect(paused.clock?.time(at: 40) == 4)
    let resumed = try #require(try decode("""
    "title":"Example","playing":1,"elapsedTimeMicros":4000000
    """))
    #expect(resumed.clock?.time(at: 33) == 7)
}

@Test func missingPlayback() throws {
    #expect(try decode("") == nil)
    #expect(try decode("\"title\":\"Ad\",\"isAdvertisement\":true") == nil)
    #expect(try decode("\"title\":\"Radio\"")?.clock == nil)
}

@Test func browserMetadata() {
    let track = Track(title: "Sky — Ocean (Official Music Video)", artist: "Sky - Topic").lookup
    #expect(track.artist == "Sky")
    #expect(track.title == "Ocean")
    #expect(Track(title: "Café", artist: "Sky").lookup.title == "Café")
    let remix = Track(title: "Ocean - Live", artist: "Sky")
    #expect(remix.lookup == remix)
}

@Test func avoidsWrongVersions() throws {
    let record = try JSONDecoder().decode(Record.self, from: Data("""
    {"trackName":"Café","artistName":"Sky","albumName":"One","duration":213,"plainLyrics":"No timing"}
    """.utf8))
    #expect(record.score(for: Track(title: "Cafe", artist: "sky", duration: 212)) != nil)
    #expect(record.score(for: Track(title: "Cafe", artist: "Sky", duration: 225)) == nil)
    #expect(record.score(for: Track(title: "Cafe", artist: "Other")) == nil)
    #expect(record.lyrics() == nil)
}
