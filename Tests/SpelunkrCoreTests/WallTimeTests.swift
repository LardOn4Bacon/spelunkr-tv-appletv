import XCTest
@testable import SpelunkrCore

final class WallTimeTests: XCTestCase {
    func testKnownUTCInstants() {
        XCTAssertEqual(WallTime(iso8601: "1970-01-01T00:00:00Z")?.unixMilliseconds, 0)
        XCTAssertEqual(WallTime(iso8601: "1970-01-01T00:00:01Z")?.unixMilliseconds, 1_000)
        XCTAssertEqual(WallTime(iso8601: "1900-01-01T00:00:00Z")?.unixMilliseconds, -2_208_988_800_000)
        XCTAssertEqual(WallTime(iso8601: "2000-01-01T00:00:00Z")?.unixMilliseconds, 946_684_800_000)
        XCTAssertEqual(WallTime(iso8601: "2024-01-01T00:00:00Z")?.unixMilliseconds, 1_704_067_200_000)
        XCTAssertEqual(WallTime(iso8601: "2024-02-29T00:00:00Z")?.unixMilliseconds, 1_709_164_800_000)
        XCTAssertEqual(WallTime(iso8601: "2024-03-01T00:00:00Z")?.unixMilliseconds, 1_709_251_200_000)
        XCTAssertEqual(WallTime(iso8601: "2026-01-01T00:00:00Z")?.unixMilliseconds, 1_767_225_600_000)
        XCTAssertEqual(WallTime(iso8601: "2026-06-01T00:00:00Z")?.unixMilliseconds, 1_780_272_000_000)

        let leapDay = WallTime(iso8601: "2024-02-29T00:00:00Z")!.unixMilliseconds
        let march = WallTime(iso8601: "2024-03-01T00:00:00Z")!.unixMilliseconds
        XCTAssertEqual(march - leapDay, 86_400_000)
    }

    func testFractionalSecondsAndRejections() {
        XCTAssertEqual(WallTime(iso8601: "1970-01-01T00:00:00.5Z")?.unixMilliseconds, 500)
        XCTAssertEqual(WallTime(iso8601: "1970-01-01T00:00:00.50Z")?.unixMilliseconds, 500)
        XCTAssertEqual(WallTime(iso8601: "1970-01-01T00:00:00.500Z")?.unixMilliseconds, 500)
        XCTAssertEqual(WallTime(iso8601: "1970-01-01T00:00:00.05Z")?.unixMilliseconds, 50)
        XCTAssertNil(WallTime(iso8601: "2023-02-29T00:00:00Z"))
        XCTAssertNil(WallTime(iso8601: "2024-01-01T00:00:00+00:00"))
        XCTAssertNil(WallTime(iso8601: "not a time"))
        XCTAssertNil(WallTime(iso8601: "1970-01-01 00:00:00Z"))
    }
}
