import XCTest
@testable import SpelunkrCore

final class ScheduleTests: XCTestCase {
    func testEpochPlaysTheFirstTapeAtOffsetZero() {
        let channel = Fixture.channel(items: [Fixture.tape("A", seconds: 100), Fixture.tape("B", seconds: 200)])
        let slot = air(channel, gap: 10, at: 0)
        XCTAssertTape(slot, title: "A", cycle: 0, itemIndex: 0, offsetMs: 0, remainingMs: 100_000, clipped: false)
        if case .tape(let tape) = slot {
            XCTAssertEqual(tape.entryEnd.unixMilliseconds - tape.entryStart.unixMilliseconds, 100_000)
        }
    }

    func testMidTapeOffsetIsTheElapsedMilliseconds() {
        let channel = Fixture.channel(items: [Fixture.tape("A", seconds: 100, inS: 0)])
        // 50.5 seconds into a 100 second tape.
        XCTAssertTape(
            air(channel, gap: 10, at: 50_500),
            title: "A",
            cycle: 0,
            itemIndex: 0,
            offsetMs: 50_500,
            mediaMs: 50_500,
            remainingMs: 49_500,
            clipped: false
        )
    }

    func testInPointShiftsMediaTimeWithoutChangingTheAiring() {
        let channel = Fixture.channel(items: [Fixture.tape("A", seconds: 40, inS: 7)])
        // 2.5 seconds of air. The file position is inS plus that, 9.5 seconds.
        XCTAssertTape(
            air(channel, gap: 0, at: 2_500),
            title: "A",
            cycle: 0,
            itemIndex: 0,
            offsetMs: 2_500,
            mediaMs: 9_500
        )
    }

    func testExactTapeEndIsTheBreakAndExactBreakEndIsTheNextTape() {
        let channel = Fixture.channel(items: [Fixture.tape("A", seconds: 100), Fixture.tape("B", seconds: 200)])
        XCTAssertBreak(air(channel, gap: 10, at: 100_000), kind: .gap, next: "B", cycle: 0, elapsedMs: 0, remainingMs: 10_000)
        XCTAssertBreak(air(channel, gap: 10, at: 109_999), kind: .gap, next: "B", cycle: 0, elapsedMs: 9_999, remainingMs: 1)
        XCTAssertTape(air(channel, gap: 10, at: 110_000), title: "B", cycle: 0, itemIndex: 1, offsetMs: 0)
    }

    func testGaplessModelIsWrongInsideTheBreakAndOnTheLaterTape() {
        // A 100s, gap 10s, B 200s. At 105s a gapless loop is 5s into B.
        // The schedule is still in the 10s break. At 120s the schedule is 10s into B
        // because B did not start until 110s; gapless is already 20s into B.
        let durations = [100, 200]
        let channel = Fixture.channel(items: durations.map { Fixture.tape($0 == 100 ? "A" : "B", seconds: $0) })

        let atBreak = air(channel, gap: 10, at: 105_000)
        XCTAssertBreak(atBreak, kind: .gap, next: "B", cycle: 0, elapsedMs: 5_000, remainingMs: 5_000)
        let gaplessAtBreak = gapless(elapsedMs: 105_000, durations: durations)
        XCTAssertEqual(gaplessAtBreak.index, 1)
        XCTAssertEqual(gaplessAtBreak.offsetMs, 5_000)
        if case .tape = atBreak {
            XCTFail("the break must not be reported as a tape")
        }

        XCTAssertTape(air(channel, gap: 10, at: 120_000), title: "B", cycle: 0, itemIndex: 1, offsetMs: 10_000)
        let gaplessLater = gapless(elapsedMs: 120_000, durations: durations)
        XCTAssertEqual(gaplessLater.offsetMs, 20_000)
        XCTAssertNotEqual(gaplessLater.offsetMs, 10_000)
    }

    func testBreakAfterTheLastTapeHoldsTheCycleOpen() {
        // Without the trailing 5s break the next cycle would start at 25s.
        // At 29.999s the schedule is still in cycle 0's trailing break.
        let channel = Fixture.channel(items: [Fixture.tape("A", seconds: 10), Fixture.tape("B", seconds: 10)])
        XCTAssertBreak(air(channel, gap: 5, at: 29_999), kind: .gap, next: "A", cycle: 0, elapsedMs: 4_999, remainingMs: 1)
        XCTAssertTape(air(channel, gap: 5, at: 30_000), title: "A", cycle: 1, itemIndex: 0, offsetMs: 0)
        XCTAssertTape(air(channel, gap: 5, at: 60_000), title: "A", cycle: 2, itemIndex: 0, offsetMs: 0)
    }

    func testZeroGapAbutsTapesAndDoesNotInsertABreak() {
        let channel = Fixture.channel(items: [Fixture.tape("A", seconds: 10), Fixture.tape("B", seconds: 20)])
        XCTAssertTape(air(channel, gap: 0, at: 9_999), title: "A", cycle: 0, itemIndex: 0, offsetMs: 9_999)
        XCTAssertTape(air(channel, gap: 0, at: 10_000), title: "B", cycle: 0, itemIndex: 1, offsetMs: 0)
        XCTAssertTape(air(channel, gap: 0, at: 30_000), title: "A", cycle: 1, itemIndex: 0, offsetMs: 0)
    }

    func testCycleZeroStartsAtStartIndexAndLaterCyclesPlayTheFullList() {
        // Cycle 0 is B then C. The break after C leads into A, not back to B.
        // Cycle 1 plays A, which cycle 0 skipped.
        let channel = Fixture.channel(
            items: [Fixture.tape("A", seconds: 10), Fixture.tape("B", seconds: 20), Fixture.tape("C", seconds: 30)],
            startIndex: 2
        )
        XCTAssertTape(air(channel, gap: 1, at: 0), title: "C", cycle: 0, itemIndex: 2, offsetMs: 0)
        XCTAssertBreak(air(channel, gap: 1, at: 30_000), kind: .gap, next: "A", cycle: 0, elapsedMs: 0, remainingMs: 1_000)
        XCTAssertTape(air(channel, gap: 1, at: 31_000), title: "A", cycle: 1, itemIndex: 0, offsetMs: 0)
        // Full cycle is 10+1+20+1+30+1 = 63s, so cycle 2 starts at 31+63 = 94s.
        XCTAssertTape(air(channel, gap: 1, at: 94_000), title: "A", cycle: 2, itemIndex: 0, offsetMs: 0)
    }

    func testBeforeTheEpochTheChannelIsOffAirOnTheStartIndexTape() {
        let channel = Fixture.channel(
            items: [Fixture.tape("A", seconds: 10), Fixture.tape("B", seconds: 10)],
            startIndex: 1,
            epoch: 5_000
        )
        let slot = air(channel, gap: 1, at: 4_999)
        guard case .offAir(let off) = slot else {
            return XCTFail("expected off air, got \(slot)")
        }
        XCTAssertEqual(off.startsAt.unixMilliseconds, 5_000)
        XCTAssertEqual(off.firstItem.title, "B")
        XCTAssertEqual(off.firstItemIndex, 1)
        XCTAssertTape(air(channel, gap: 1, at: 5_000), title: "B", cycle: 0, itemIndex: 1, offsetMs: 0)
    }

    func testNewestEffectiveVersionWinsAndClipsTheRunningEntry() {
        let old = ChannelVersion(
            effectiveAt: WallTime(unixMilliseconds: 0),
            epoch: WallTime(unixMilliseconds: 0),
            startIndex: 0,
            items: [Fixture.tape("OLD", seconds: 1_000)]
        )
        let newer = ChannelVersion(
            effectiveAt: WallTime(unixMilliseconds: 5_000),
            epoch: WallTime(unixMilliseconds: 5_000),
            startIndex: 0,
            items: [Fixture.tape("NEW", seconds: 1_000)]
        )
        // Listed newest-first on purpose. Order on the dial follows effectiveAt, not source order.
        let channel = Fixture.channel(items: [], versions: [newer, old])

        let before = air(channel, gap: 8, at: 4_999)
        XCTAssertTape(before, title: "OLD", cycle: 0, itemIndex: 0, offsetMs: 4_999, remainingMs: 1, clipped: true)
        if case .tape(let tape) = before {
            XCTAssertEqual(tape.versionEffectiveAt.unixMilliseconds, 0)
            XCTAssertEqual(tape.entryEnd.unixMilliseconds, 5_000)
            XCTAssertEqual(tape.naturalEnd.unixMilliseconds, 1_000_000)
            XCTAssertEqual(tape.naturalEnd.unixMilliseconds - 4_999, 995_001)
        }

        let atHandover = air(channel, gap: 8, at: 5_000)
        XCTAssertTape(atHandover, title: "NEW", cycle: 0, itemIndex: 0, offsetMs: 0, clipped: false)
        if case .tape(let tape) = atHandover {
            XCTAssertEqual(tape.versionEffectiveAt.unixMilliseconds, 5_000)
        }
    }

    func testABreakIsClippedWhenTheNextVersionStartsDuringIt() {
        let old = ChannelVersion(
            effectiveAt: WallTime(unixMilliseconds: 0),
            epoch: WallTime(unixMilliseconds: 0),
            startIndex: 0,
            items: [Fixture.tape("A", seconds: 100), Fixture.tape("B", seconds: 100)]
        )
        let newer = ChannelVersion(
            effectiveAt: WallTime(unixMilliseconds: 105_000),
            epoch: WallTime(unixMilliseconds: 105_000),
            startIndex: 0,
            items: [Fixture.tape("C", seconds: 10)]
        )
        let channel = Fixture.channel(items: [], versions: [old, newer])
        // The 10s break runs 100s–110s, but the next version starts at 105s.
        XCTAssertBreak(
            air(channel, gap: 10, at: 102_000),
            kind: .gap,
            next: "B",
            cycle: 0,
            elapsedMs: 2_000,
            remainingMs: 3_000,
            clipped: true
        )
        XCTAssertTape(air(channel, gap: 10, at: 105_000), title: "C", cycle: 0, itemIndex: 0, offsetMs: 0)
    }

    func testTheMiddleVersionIsTheOneOnAir() {
        let versions = [0, 5_000, 20_000].map { instant in
            ChannelVersion(
                effectiveAt: WallTime(unixMilliseconds: Int64(instant)),
                epoch: WallTime(unixMilliseconds: Int64(instant)),
                startIndex: 0,
                items: [Fixture.tape("V\(instant)", seconds: 1_000)]
            )
        }
        let channel = Fixture.channel(items: [], versions: versions)
        XCTAssertTape(air(channel, gap: 0, at: 4_999), title: "V0", cycle: 0, itemIndex: 0, offsetMs: 4_999, remainingMs: 1, clipped: true)
        XCTAssertTape(air(channel, gap: 0, at: 5_000), title: "V5000", cycle: 0, itemIndex: 0, offsetMs: 0)
        XCTAssertTape(air(channel, gap: 0, at: 19_999), title: "V5000", cycle: 0, itemIndex: 0, offsetMs: 14_999, remainingMs: 1, clipped: true)
        XCTAssertTape(air(channel, gap: 0, at: 20_000), title: "V20000", cycle: 0, itemIndex: 0, offsetMs: 0, clipped: false)
    }

    func testWhenNoVersionIsEffectiveYetTheOldestIsUsed() {
        let early = ChannelVersion(
            effectiveAt: WallTime(unixMilliseconds: 5_000),
            epoch: WallTime(unixMilliseconds: 5_000),
            startIndex: 0,
            items: [Fixture.tape("EARLY", seconds: 10)]
        )
        let late = ChannelVersion(
            effectiveAt: WallTime(unixMilliseconds: 9_000),
            epoch: WallTime(unixMilliseconds: 9_000),
            startIndex: 0,
            items: [Fixture.tape("LATE", seconds: 10)]
        )
        let channel = Fixture.channel(items: [], versions: [late, early])
        let slot = air(channel, gap: 0, at: 1_000)
        guard case .offAir(let off) = slot else {
            return XCTFail("expected off air, got \(slot)")
        }
        XCTAssertEqual(off.versionEffectiveAt.unixMilliseconds, 5_000)
        XCTAssertEqual(off.firstItem.title, "EARLY")
        XCTAssertEqual(off.startsAt.unixMilliseconds, 5_000)
    }

    func testASelectedVersionBeforeItsEpochIsOffAir() {
        // effectiveAt has passed, but this edition's cycle 0 has not started.
        let channel = Fixture.channel(
            items: [Fixture.tape("A", seconds: 100)],
            epoch: 10_000,
            effectiveAt: 0
        )
        let slot = air(channel, gap: 0, at: 5_000)
        guard case .offAir(let off) = slot else {
            return XCTFail("expected off air, got \(slot)")
        }
        XCTAssertEqual(off.startsAt.unixMilliseconds, 10_000)
        XCTAssertEqual(off.versionEffectiveAt.unixMilliseconds, 0)
    }

    func testAnEpochThatAlreadyPassedPlaysEvenIfEffectiveAtIsStillAhead() {
        // No version has effectiveAt <= now, so the oldest edition is the fallback,
        // and its own epoch has already started.
        let channel = Fixture.channel(
            items: [Fixture.tape("A", seconds: 100)],
            epoch: 0,
            effectiveAt: 10_000
        )
        XCTAssertTape(air(channel, gap: 0, at: 5_000), title: "A", cycle: 0, itemIndex: 0, offsetMs: 5_000, clipped: false)
    }

    func testUpNextCardInsideABlockAndFullGapWhenTheBlockFills() {
        // 60 + 60 + 30, block length 100, card 5, full gap 10.
        // A, 5s card, B, then the block is full so the 10s gap, then C.
        let channel = Fixture.channel(
            items: [Fixture.tape("A", seconds: 60), Fixture.tape("B", seconds: 60), Fixture.tape("C", seconds: 30)],
            block: BlockSchedule(lengthSeconds: 100, cardSeconds: 5)
        )
        XCTAssertBreak(air(channel, gap: 10, at: 60_000), kind: .upNext, next: "B", cycle: 0, elapsedMs: 0, remainingMs: 5_000)
        XCTAssertTape(air(channel, gap: 10, at: 65_000), title: "B", cycle: 0, itemIndex: 1, offsetMs: 0)
        XCTAssertBreak(air(channel, gap: 10, at: 130_000), kind: .gap, next: "C", cycle: 0, elapsedMs: 5_000, remainingMs: 5_000)
        XCTAssertTape(air(channel, gap: 10, at: 135_000), title: "C", cycle: 0, itemIndex: 2, offsetMs: 0)

        // A card after every tape, including the block boundary, would start C at 130s.
        // The schedule is still in the full gap there.
        let cardOnlyStartOfC = (60 + 5 + 60 + 5) * 1_000
        XCTAssertEqual(cardOnlyStartOfC, 130_000)
        if case .tape = air(channel, gap: 10, at: Int64(cardOnlyStartOfC)) {
            XCTFail("a card-only model would be on C; the block boundary is still the full gap")
        }
    }

    func testTheLastTapeOfACycleUsesTheFullGapEvenIfTheBlockIsNotFull() {
        let channel = Fixture.channel(
            items: [Fixture.tape("A", seconds: 10), Fixture.tape("B", seconds: 10)],
            block: BlockSchedule(lengthSeconds: 100, cardSeconds: 4)
        )
        XCTAssertBreak(air(channel, gap: 9, at: 10_000), kind: .upNext, next: "B", cycle: 0, elapsedMs: 0, remainingMs: 4_000)
        XCTAssertTape(air(channel, gap: 9, at: 14_000), title: "B", cycle: 0, itemIndex: 1, offsetMs: 0)
        // B ends at 24s. The last tape takes the 9s gap, not another 4s card.
        XCTAssertBreak(air(channel, gap: 9, at: 30_000), kind: .gap, next: "A", cycle: 0, elapsedMs: 6_000, remainingMs: 3_000)
        XCTAssertTape(air(channel, gap: 9, at: 33_000), title: "A", cycle: 1, itemIndex: 0, offsetMs: 0)
    }

    func testCardsPushLaterTapesSoAGaplessWalkIsWrong() {
        // 40, card 5, 40, card 5, 40, then the block is full.
        // At 100s the schedule is 10s into C. Ignoring the two cards would say 20s into C.
        let channel = Fixture.channel(
            items: [Fixture.tape("A", seconds: 40), Fixture.tape("B", seconds: 40), Fixture.tape("C", seconds: 40)],
            block: BlockSchedule(lengthSeconds: 100, cardSeconds: 5)
        )
        XCTAssertTape(air(channel, gap: 20, at: 100_000), title: "C", cycle: 0, itemIndex: 2, offsetMs: 10_000)
        let gapless = gapless(elapsedMs: 100_000, durations: [40, 40, 40])
        XCTAssertEqual(gapless.index, 2)
        XCTAssertEqual(gapless.offsetMs, 20_000)
    }

    func testUnknownChannelReturnsNil() {
        let lineup = Lineup(gapSeconds: 8, channels: [Fixture.channel(id: "homeroom", items: [Fixture.tape("A", seconds: 10)])])
        XCTAssertNil(Schedule.airing(lineup: lineup, channelID: "missing", at: WallTime(unixMilliseconds: 0)))
        XCTAssertNotNil(Schedule.airing(lineup: lineup, channelID: "homeroom", at: WallTime(unixMilliseconds: 0)))
    }

    private func gapless(elapsedMs: Int64, durations: [Int]) -> (index: Int, offsetMs: Int64) {
        let total = durations.reduce(Int64(0)) { $0 + Int64($1) * 1_000 }
        var position = elapsedMs % total
        for (index, duration) in durations.enumerated() {
            let ms = Int64(duration) * 1_000
            if position < ms {
                return (index, position)
            }
            position -= ms
        }
        XCTFail("gapless walk missed every tape")
        return (-1, -1)
    }
}
