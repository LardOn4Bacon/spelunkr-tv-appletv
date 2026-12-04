import XCTest
@testable import Spelunkr

final class DigitEntryTests: XCTestCase {
    func testThirdDigitCommitsImmediately() {
        var entry = DigitEntry()
        XCTAssertEqual(entry.type(1, at: time(0)), .typing("1"))
        XCTAssertEqual(entry.type(0, at: time(200)), .typing("10"))
        XCTAssertEqual(entry.type(1, at: time(400)), .commit(101))
        XCTAssertEqual(entry.digits, "")
    }

    func testIdleCommitsAfterOneAndAHalfSecondsAndConfirmCommitsEarly() {
        var entry = DigitEntry()
        XCTAssertEqual(entry.type(3, at: time(0)), .typing("3"))
        XCTAssertNil(entry.tick(at: time(1_499)))
        XCTAssertEqual(entry.digits, "3")
        XCTAssertEqual(entry.tick(at: time(1_500)), .commit(3))

        XCTAssertEqual(entry.type(1, at: time(0)), .typing("1"))
        XCTAssertEqual(entry.type(0, at: time(1_000)), .typing("10"))
        XCTAssertNil(entry.tick(at: time(2_499)))
        XCTAssertEqual(entry.tick(at: time(2_500)), .commit(10))

        XCTAssertEqual(entry.type(0, at: time(0)), .typing("0"))
        XCTAssertEqual(entry.type(2, at: time(100)), .typing("02"))
        XCTAssertEqual(entry.confirm(), .commit(2))
        XCTAssertNil(entry.confirm())
    }

    func testBackspaceResetsTheIdleTimer() {
        var entry = DigitEntry()
        XCTAssertEqual(entry.type(1, at: time(0)), .typing("1"))
        XCTAssertEqual(entry.type(2, at: time(100)), .typing("12"))
        XCTAssertEqual(entry.backspace(at: time(1_000)), .typing("1"))
        XCTAssertNil(entry.tick(at: time(2_499)))
        XCTAssertEqual(entry.tick(at: time(2_500)), .commit(1))
    }

    func testUnknownDialIsIgnoredAndAKnownDialResolves() {
        let lineup = Lineup(gapSeconds: 0, channels: [
            Channel(
                id: "four",
                dial: 4,
                name: "Four",
                theme: "t",
                versions: [
                    ChannelVersion(
                        effectiveAt: WallTime(unixMilliseconds: 0),
                        epoch: WallTime(unixMilliseconds: 0),
                        startIndex: 0,
                        items: [Tape(archiveID: "a", file: "a.mp4", duration: 10, title: "A")]
                    ),
                ]
            ),
        ])
        XCTAssertEqual(DigitEntry.channelID(for: 4, in: lineup), "four")
        XCTAssertEqual(DigitEntry.channelID(for: 2, in: lineup), nil)
        XCTAssertNil(DigitEntry.channelID(for: 999, in: lineup))
    }

    func testDoublePressPlayPauseIsLastChannel() {
        var gesture = PlayPauseGesture()
        XCTAssertFalse(gesture.press(at: date(10)))
        XCTAssertFalse(gesture.press(at: date(10.5)))
        XCTAssertTrue(gesture.press(at: date(10.8)))
        XCTAssertFalse(gesture.press(at: date(12)))
        XCTAssertTrue(gesture.press(at: date(12.4)))
    }

    private func time(_ milliseconds: Int64) -> WallTime {
        WallTime(unixMilliseconds: milliseconds)
    }

    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }
}
