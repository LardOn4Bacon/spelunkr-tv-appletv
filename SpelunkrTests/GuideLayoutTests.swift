import XCTest
@testable import Spelunkr

@MainActor
final class GuideLayoutTests: XCTestCase {
    func testWindowOpensOnTheHalfHourThatContainsNow() {
        let half = GuideWindow.halfHourMs
        let now = WallTime(unixMilliseconds: half * 5 + 60_000)
        XCTAssertEqual(GuideWindow.floorToHalfHour(now).unixMilliseconds, half * 5)
        let onTheMark = WallTime(unixMilliseconds: half * 5)
        XCTAssertEqual(GuideWindow.floorToHalfHour(onTheMark).unixMilliseconds, half * 5)

        let opened = GuideWindow.opening(at: now)
        XCTAssertEqual(opened.start.unixMilliseconds, half * 5)
        XCTAssertEqual(opened.zoom, .threeHours)
        XCTAssertEqual(opened.end.unixMilliseconds, half * 5 + GuideZoom.threeHours.milliseconds)
    }

    func testColumnsStayOnHalfHoursAndTicksFollowTheZoom() {
        let window = GuideWindow(start: WallTime(unixMilliseconds: 0), zoom: .threeHours)
        XCTAssertEqual(window.columnMarks().map(\.unixMilliseconds), [
            0,
            GuideWindow.halfHourMs,
            GuideWindow.halfHourMs * 2,
            GuideWindow.halfHourMs * 3,
            GuideWindow.halfHourMs * 4,
            GuideWindow.halfHourMs * 5,
        ])
        XCTAssertEqual(GuideZoom.oneHour.tickMilliseconds, 15 * 60 * 1_000)
        XCTAssertEqual(GuideZoom.threeHours.tickMilliseconds, 30 * 60 * 1_000)
        XCTAssertEqual(GuideZoom.sixHours.tickMilliseconds, 60 * 60 * 1_000)
        let hour = GuideWindow(start: WallTime(unixMilliseconds: 0), zoom: .oneHour)
        XCTAssertEqual(hour.tickMarks().count, 4)
        XCTAssertEqual(GuideWindow(start: WallTime(unixMilliseconds: 0), zoom: .sixHours).tickMarks().count, 6)
    }

    func testProgramsClipAtTheWindowAndBreaksFoldIntoTheTape() {
        let (lineup, channel) = hourTapes()
        let fullHour = GuideWindow(start: WallTime(unixMilliseconds: 0), zoom: .oneHour)
        let firstOnly = GuideLayout.programs(on: channel, lineup: lineup, window: fullHour)
        XCTAssertEqual(firstOnly.map(\.title), ["Hour"])
        XCTAssertEqual(firstOnly[0].fractionX, 0, accuracy: 0.000_001)
        XCTAssertEqual(firstOnly[0].fractionWidth, 1, accuracy: 0.000_001)
        XCTAssertEqual(firstOnly[0].endsAt.unixMilliseconds, 3_610_000)

        let later = GuideWindow(start: WallTime(unixMilliseconds: 1_800_000), zoom: .oneHour)
        let both = GuideLayout.programs(on: channel, lineup: lineup, window: later)
        XCTAssertEqual(both.map(\.title), ["Hour", "Next"])
        XCTAssertEqual(both[0].fractionX, 0, accuracy: 0.000_001)
        XCTAssertEqual(both[0].startsAt.unixMilliseconds, 0)
        XCTAssertEqual(both[1].startsAt, both[0].endsAt)
        XCTAssertEqual(both[0].fractionWidth, 1_810_000 / 3_600_000, accuracy: 0.000_001)
        XCTAssertEqual(both[1].fractionX, 1_810_000 / 3_600_000, accuracy: 0.000_001)
        XCTAssertEqual(both[1].fractionX + both[1].fractionWidth, 1, accuracy: 0.000_001)
    }

    func testNowMarkerAndZoomAndLookahead() {
        let start = WallTime(unixMilliseconds: 0)
        let hour = GuideWindow(start: start, zoom: .oneHour)
        XCTAssertEqual(hour.nowFraction(WallTime(unixMilliseconds: 0)), 0)
        XCTAssertEqual(hour.nowFraction(WallTime(unixMilliseconds: 1_800_000)) ?? -1, 0.5, accuracy: 0.000_001)
        XCTAssertNil(hour.nowFraction(WallTime(unixMilliseconds: -1)))
        XCTAssertNil(hour.nowFraction(hour.end.adding(milliseconds: 1)))

        let now = WallTime(unixMilliseconds: 20 * 60 * 1_000)
        let opened = GuideWindow.opening(at: now, zoom: .threeHours)
        XCTAssertEqual(opened.zoomed(to: .oneHour, now: now).zoom, .oneHour)
        XCTAssertEqual(opened.zoomed(to: .sixHours, now: now).end.unixMilliseconds - opened.start.unixMilliseconds, GuideZoom.sixHours.milliseconds)

        var paged = opened
        for _ in 0..<80 {
            paged = paged.shifted(byHalfHours: 1, now: now)
        }
        XCTAssertLessThanOrEqual(paged.end.unixMilliseconds, now.unixMilliseconds + GuideWindow.lookaheadMs)
        XCTAssertGreaterThanOrEqual(paged.start.unixMilliseconds, GuideWindow.floorToHalfHour(now).unixMilliseconds)
        let earlier = paged.shifted(byHalfHours: -1_000, now: now)
        XCTAssertEqual(earlier.start, GuideWindow.floorToHalfHour(now))
    }

    private func hourTapes() -> (Lineup, Channel) {
        let channel = Channel(
            id: "c",
            dial: 1,
            name: "C",
            theme: "test",
            versions: [
                ChannelVersion(
                    effectiveAt: WallTime(unixMilliseconds: 0),
                    epoch: WallTime(unixMilliseconds: 0),
                    startIndex: 0,
                    items: [
                        Tape(archiveID: "a", file: "a.mp4", duration: 3_600, title: "Hour"),
                        Tape(archiveID: "b", file: "b.mp4", duration: 3_600, title: "Next"),
                    ]
                ),
            ]
        )
        return (Lineup(gapSeconds: 10, channels: [channel]), channel)
    }
}
