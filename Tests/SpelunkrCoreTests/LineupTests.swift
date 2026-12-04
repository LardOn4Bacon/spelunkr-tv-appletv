import XCTest
@testable import SpelunkrCore

final class LineupTests: XCTestCase {
    func testOmittedInPointDefaultsToZeroAndAnExplicitOneIsKept() throws {
        let lineup = try decode("""
        {"gapSeconds":0,"channels":[{"id":"x","dial":1,"name":"X","theme":"t","versions":[
          {"effectiveAt":"1970-01-01T00:00:00Z","epoch":"1970-01-01T00:00:00Z","startIndex":0,"items":[
            {"archiveID":"a","file":"a.mp4","duration":30,"title":"Plain"},
            {"archiveID":"b","file":"b.mp4","duration":30,"inS":4,"title":"Trimmed"}
          ]}
        ]}]}
        """)
        let items = lineup.channel(id: "x")!.versions[0].items
        XCTAssertEqual(items[0].inS, 0)
        XCTAssertEqual(items[1].inS, 4)
        let trimmed = Schedule.airing(lineup: lineup, channelID: "x", at: WallTime(unixMilliseconds: 32_500))
        XCTAssertTape(trimmed!, title: "Trimmed", cycle: 0, itemIndex: 1, offsetMs: 2_500, mediaMs: 6_500)
    }

    func testChannelGapOverrideReplacesTheLineupGap() throws {
        let lineup = try decode("""
        {"gapSeconds":8,"channels":[{"id":"x","dial":4,"name":"X","theme":"t","gapSeconds":3,"versions":[
          {"effectiveAt":"1970-01-01T00:00:00Z","epoch":"1970-01-01T00:00:00Z","startIndex":0,"items":[
            {"archiveID":"a","file":"a.mp4","duration":10,"title":"A"},
            {"archiveID":"b","file":"b.mp4","duration":10,"title":"B"}
          ]}
        ]}]}
        """)
        let atThirteen = Schedule.airing(lineup: lineup, channelID: "x", at: WallTime(unixMilliseconds: 13_000))
        XCTAssertTape(atThirteen!, title: "B", cycle: 0, itemIndex: 1, offsetMs: 0)
        // The lineup's 8 second gap would still be in the break at 13 seconds.
        XCTAssertBreak(
            Schedule.airing(lineup: lineup, channelID: "x", at: WallTime(unixMilliseconds: 12_000))!,
            kind: .gap,
            next: "B",
            cycle: 0,
            elapsedMs: 2_000,
            remainingMs: 1_000
        )
    }

    func testInvalidLineupsThrow() {
        XCTAssertThrowsError(try decode(channelJSON(duration: 0))) { error in
            XCTAssertEqual(error as? LineupError, .invalidDuration(channel: "x", title: "A", duration: 0))
        }
        XCTAssertThrowsError(try decode(channelJSON(startIndex: 3))) { error in
            XCTAssertEqual(error as? LineupError, .invalidStartIndex(channel: "x", startIndex: 3, itemCount: 1))
        }
        XCTAssertThrowsError(try decode(channelJSON(dial: 0))) { error in
            XCTAssertEqual(error as? LineupError, .invalidDial(channel: "x", dial: 0))
        }
        XCTAssertThrowsError(try decode(channelJSON(dial: 1000))) { error in
            XCTAssertEqual(error as? LineupError, .invalidDial(channel: "x", dial: 1000))
        }
        XCTAssertThrowsError(try decode(channelJSON(gap: -1))) { error in
            XCTAssertEqual(error as? LineupError, .invalidGap(-1))
        }
        XCTAssertThrowsError(try decode(channelJSON(timestamp: "tomorrow"))) { error in
            XCTAssertEqual(error as? LineupError, .badTimestamp("tomorrow"))
        }
        XCTAssertThrowsError(try decode(channelJSON(inS: -2))) { error in
            XCTAssertEqual(error as? LineupError, .invalidInPoint(channel: "x", title: "A", inS: -2))
        }
    }

    func testDuplicateIdentityThrows() {
        let json = """
        {"gapSeconds":0,"channels":[
          {"id":"x","dial":1,"name":"X","theme":"t","versions":[{"effectiveAt":"1970-01-01T00:00:00Z","epoch":"1970-01-01T00:00:00Z","startIndex":0,"items":[{"archiveID":"a","file":"a.mp4","duration":10,"title":"A"}]}]},
          {"id":"x","dial":2,"name":"Y","theme":"t","versions":[{"effectiveAt":"1970-01-01T00:00:00Z","epoch":"1970-01-01T00:00:00Z","startIndex":0,"items":[{"archiveID":"b","file":"b.mp4","duration":10,"title":"B"}]}]}
        ]}
        """
        XCTAssertThrowsError(try decode(json)) { error in
            XCTAssertEqual(error as? LineupError, .duplicateChannel("x"))
        }
    }

    func testDownloadURLPercentEncodesTheFileName() {
        XCTAssertEqual(
            ArchiveMedia.downloadURL(archiveID: "wacky-tunes-episode-9-the-karnival-kid", file: "wacky tunes episode 9 the karnival kid.mp4").absoluteString,
            "https://archive.org/download/wacky-tunes-episode-9-the-karnival-kid/wacky%20tunes%20episode%209%20the%20karnival%20kid.mp4"
        )
        XCTAssertEqual(
            ArchiveMedia.downloadURL(archiveID: "the-joy-of-painting-ii-uk-fanmade-vhs-1987", file: "Fanmade Tape 2 - CHAPTER II.ia.mp4").absoluteString,
            "https://archive.org/download/the-joy-of-painting-ii-uk-fanmade-vhs-1987/Fanmade%20Tape%202%20-%20CHAPTER%20II.ia.mp4"
        )
        XCTAssertEqual(ArchiveMedia.percentEncodePathSegment("a&b[c].mp4"), "a%26b%5Bc%5D.mp4")
        XCTAssertEqual(ArchiveMedia.percentEncodePathSegment("keep-._~"), "keep-._~")
    }

    private func decode(_ json: String) throws -> Lineup {
        try Lineup.load(Data(json.utf8))
    }

    private func channelJSON(
        duration: Int = 10,
        startIndex: Int = 0,
        dial: Int = 1,
        gap: Int = 0,
        timestamp: String = "1970-01-01T00:00:00Z",
        inS: Int? = nil
    ) -> String {
        let inPoint = inS.map { ",\"inS\":\($0)" } ?? ""
        return """
        {"gapSeconds":\(gap),"channels":[{"id":"x","dial":\(dial),"name":"X","theme":"t","versions":[
          {"effectiveAt":"\(timestamp)","epoch":"\(timestamp)","startIndex":\(startIndex),"items":[
            {"archiveID":"a","file":"a.mp4","duration":\(duration)\(inPoint),"title":"A"}
          ]}
        ]}]}
        """
    }
}
