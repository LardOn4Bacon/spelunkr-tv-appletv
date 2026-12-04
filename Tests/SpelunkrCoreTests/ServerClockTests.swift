import XCTest
@testable import SpelunkrCore

final class ServerClockTests: XCTestCase {
    func testMidpointIsHalfwayThroughTheRoundTrip() {
        XCTAssertEqual(ServerClock.midpoint(requestSentUnixSeconds: 0, responseReceivedUnixSeconds: 10), 5)
        XCTAssertEqual(ServerClock.midpoint(requestSentUnixSeconds: 1_000, responseReceivedUnixSeconds: 1_000.5), 1_000.25)
        XCTAssertEqual(ServerClock.correctionThreshold, 2)
    }

    func testServerDateIsUsedOnlyWhenItDiffersByMoreThanTwoSeconds() {
        let within = ServerClock.correction(serverUnixSeconds: 102, localMidpointUnixSeconds: 100)
        XCTAssertEqual(within.skewSeconds, 0)
        XCTAssertFalse(within.usedServerDate)

        let exact = ServerClock.correction(serverUnixSeconds: 100, localMidpointUnixSeconds: 98)
        XCTAssertEqual(exact.skewSeconds, 0)
        XCTAssertFalse(exact.usedServerDate)

        let behind = ServerClock.correction(serverUnixSeconds: 98, localMidpointUnixSeconds: 100)
        XCTAssertEqual(behind.skewSeconds, 0)
        XCTAssertFalse(behind.usedServerDate)

        let ahead = ServerClock.correction(serverUnixSeconds: 103, localMidpointUnixSeconds: 100)
        XCTAssertEqual(ahead.skewSeconds, 3)
        XCTAssertTrue(ahead.usedServerDate)

        let late = ServerClock.correction(serverUnixSeconds: 97, localMidpointUnixSeconds: 100)
        XCTAssertEqual(late.skewSeconds, -3)
        XCTAssertTrue(late.usedServerDate)
    }

    func testAMissingDateHeaderDoesNotMoveTheClock() {
        let correction = ServerClock.correction(serverUnixSeconds: nil, localMidpointUnixSeconds: 100)
        XCTAssertEqual(correction.skewSeconds, 0)
        XCTAssertFalse(correction.usedServerDate)
    }

    func testTheComparisonUsesTheRoundTripMidpoint() {
        // Sent at 0, received at 10, midpoint 5, server date 8.
        // Against the midpoint the delta is 3, so the skew is 3.
        // Against the send time the delta would be 8. Against the receive time it would be -2, which is not applied.
        let midpoint = ServerClock.midpoint(requestSentUnixSeconds: 0, responseReceivedUnixSeconds: 10)
        XCTAssertEqual(midpoint, 5)
        let correction = ServerClock.correction(serverUnixSeconds: 8, localMidpointUnixSeconds: midpoint)
        XCTAssertEqual(correction.skewSeconds, 3)
        XCTAssertTrue(correction.usedServerDate)
    }

    func testCorrectedClockRoundsTheSkewToTheNearestMillisecond() {
        XCTAssertEqual(
            ServerClock.correctedUnixMilliseconds(localUnixMilliseconds: 1_000_000, skewSeconds: 0),
            1_000_000
        )
        XCTAssertEqual(
            ServerClock.correctedUnixMilliseconds(localUnixMilliseconds: 1_000_000, skewSeconds: 3.5),
            1_003_500
        )
        XCTAssertEqual(
            ServerClock.correctedUnixMilliseconds(localUnixMilliseconds: 1_000_000, skewSeconds: -2.5),
            997_500
        )
    }

    func testHTTPDateParsesToTheSameInstantAsTheLineupClock() {
        let parsed = ServerClock.parseHTTPDate("Thu, 01 Jan 2026 00:00:00 GMT")
        XCTAssertEqual(parsed?.unixMilliseconds, 1_767_225_600_000)
        XCTAssertEqual(parsed, WallTime(iso8601: "2026-01-01T00:00:00Z"))
        XCTAssertEqual(
            ServerClock.parseHTTPDate("Thu, 01 Jan 2026 00:00:00 UTC")?.unixMilliseconds,
            1_767_225_600_000
        )
        XCTAssertNil(ServerClock.parseHTTPDate("not-a-date"))
        XCTAssertNil(ServerClock.parseHTTPDate(""))
        XCTAssertNil(ServerClock.parseHTTPDate("Thu, 01 Jan 2026 00:00:00 EST"))
    }
}
