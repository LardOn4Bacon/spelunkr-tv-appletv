import XCTest
@testable import SpelunkrCore

final class SampleLineupTests: XCTestCase {
    private let epoch = WallTime(iso8601: "2026-01-01T00:00:00Z")!

    func testSampleLoadsThemedChannelsInDialOrder() throws {
        let lineup = try Lineup.sample()
        XCTAssertEqual(lineup.gapSeconds, 8)
        XCTAssertEqual(
            lineup.channelsInDialOrder.map(\.dial),
            [2, 12, 13, 25, 95, 97]
        )
        let themes: [(String, Int, String)] = [
            ("saturday-morning", 2, "Cartoon pictures in the Saturday-morning style"),
            ("happy-trees", 12, "Bob Ross's The Joy of Painting"),
            ("computer-chronicles", 13, "Episodes of the PBS computer series that ran from 1983 to 2002"),
            ("nature-preserve", 25, "Nature studies and films about wild places"),
            ("homeroom", 95, "Classroom guidance films from the 1950s onward"),
            ("fallout-shelter", 97, "Civil-defense instruction from the Cold War"),
        ]
        for (id, dial, theme) in themes {
            let channel = try XCTUnwrap(lineup.channel(id: id))
            XCTAssertEqual(channel.dial, dial)
            XCTAssertEqual(channel.theme, theme)
            XCTAssertFalse(channel.versions.isEmpty)
            for version in channel.versions {
                XCTAssertFalse(version.items.isEmpty)
                for item in version.items {
                    XCTAssertGreaterThan(item.duration, 0)
                    XCTAssertFalse(item.archiveID.isEmpty)
                    XCTAssertFalse(item.file.isEmpty)
                    XCTAssertGreaterThan(item.downloadURL.absoluteString.count, 0)
                }
            }
        }
        XCTAssertEqual(try XCTUnwrap(lineup.channel(id: "homeroom")).block?.lengthSeconds, 1200)
        XCTAssertEqual(try XCTUnwrap(lineup.channel(id: "homeroom")).block?.cardSeconds, 5)
        XCTAssertNil(try XCTUnwrap(lineup.channel(id: "saturday-morning")).block)
    }

    func testSampleDurationsAreTheFlooredRealLengths() throws {
        let lineup = try Lineup.sample()
        let expected: [String: [(String, String, Int)]] = [
            "saturday-morning": [
                ("the-skeleton-dance_1929", "the-skeleton-dance_1929.ia.mp4", 331),
                ("wacky-tunes-episode-9-the-karnival-kid", "wacky tunes episode 9 the karnival kid.mp4", 470),
                ("the-barn-dance", "The Barn Dance.mp4", 417),
            ],
            "happy-trees": [
                ("the-joy-of-painting-ii-uk-fanmade-vhs-1987", "Fanmade Tape 1 - CHAPTER I.ia.mp4", 4647),
                ("the-joy-of-painting-ii-uk-fanmade-vhs-1987", "Fanmade Tape 2 - CHAPTER II.ia.mp4", 3203),
                ("the-joy-of-painting-ii-uk-fanmade-vhs-1987", "Fanmade Tape 3 - CHAPTER III.ia.mp4", 3192),
            ],
            "computer-chronicles": [
                ("CC517_commodore_64", "CC517_commodore_64.mp4", 1711),
                ("TheMacin1985", "TheMacin1985.mp4", 1773),
                ("Computer1984_4", "Computer1984_4.mp4", 1732),
            ],
            "nature-preserve": [
                ("yellowstone_national_park", "yellowstone_national_park.mp4", 419),
                ("Dayatthe1928", "Dayatthe1928.mp4", 534),
                ("BirdsofP1938", "BirdsofP1938.mp4", 624),
            ],
            "homeroom": [
                ("DateWith1950", "DateWith1950.mp4", 600),
                ("SocialCo1951", "SocialCo1951.mp4", 617),
                ("FoodDoesntFly", "FoodDoesntFly.mp4", 460),
            ],
            "fallout-shelter": [
                ("DuckandC1951", "DuckandC1951.ia.mp4", 554),
                ("AtomicAl1951", "AtomicAl1951.mp4", 634),
                ("Survival1951", "Survival1951.mp4", 525),
            ],
        ]
        for (id, tapes) in expected {
            let channel = try XCTUnwrap(lineup.channel(id: id))
            for version in channel.versions {
                XCTAssertEqual(version.items.count, tapes.count, id)
                for (item, expectedTape) in zip(version.items, tapes) {
                    XCTAssertEqual(item.archiveID, expectedTape.0, id)
                    XCTAssertEqual(item.file, expectedTape.1, id)
                    XCTAssertEqual(item.duration, expectedTape.2, id)
                    XCTAssertEqual(item.inS, 0, id)
                }
            }
        }
    }

    func testSaturdayMorningCountsTheRealGap() throws {
        let lineup = try Lineup.sample()
        // Skeleton Dance is 331 seconds. The 8 second gap means the next cartoon starts at 339s,
        // not at 331s the way a gapless walk would.
        let atEnd = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "saturday-morning", at: epoch.adding(seconds: 331)))
        XCTAssertBreak(atEnd, kind: .gap, next: "The Karnival Kid", cycle: 0, elapsedMs: 0, remainingMs: 8_000, clipped: false)
        let next = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "saturday-morning", at: epoch.adding(seconds: 339)))
        XCTAssertTape(next, title: "The Karnival Kid", cycle: 0, itemIndex: 1, offsetMs: 0)

        // Cycle length = (331+8) + (470+8) + (417+8) = 1242 seconds.
        // The last second of that is still the trailing gap; the next cycle then restarts.
        let cycle = (331 + 8) + (470 + 8) + (417 + 8)
        XCTAssertEqual(cycle, 1242)
        let stillBreaking = try XCTUnwrap(Schedule.airing(
            lineup: lineup,
            channelID: "saturday-morning",
            at: epoch.adding(seconds: cycle).adding(milliseconds: -1)
        ))
        XCTAssertBreak(stillBreaking, kind: .gap, next: "The Skeleton Dance", cycle: 0, elapsedMs: 7_999, remainingMs: 1)
        let wrapped = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "saturday-morning", at: epoch.adding(seconds: cycle)))
        XCTAssertTape(wrapped, title: "The Skeleton Dance", cycle: 1, itemIndex: 0, offsetMs: 0)
    }

    func testHomeroomUpNextIsShorterThanTheBlockBoundaryGap() throws {
        let lineup = try Lineup.sample()
        // Date with Your Family is 600s. The block is still under 1200s, so the break is a 5s card.
        // Social Courtesy then runs 617s and pushes the block to 1222s, which takes the full 8s gap.
        let card = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "homeroom", at: epoch.adding(seconds: 600)))
        XCTAssertBreak(card, kind: .upNext, next: "Social Courtesy", cycle: 0, elapsedMs: 0, remainingMs: 5_000)
        let social = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "homeroom", at: epoch.adding(seconds: 605)))
        XCTAssertTape(social, title: "Social Courtesy", cycle: 0, itemIndex: 1, offsetMs: 0)

        // An 8 second gap after the first tape would still be in the break at 605s.
        // A 5 second card after every tape would start Food Doesn't Fly at 1227s.
        // The schedule is still in the 8 second block-boundary gap at 1227s, and Food starts at 1230s.
        let boundary = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "homeroom", at: epoch.adding(seconds: 1227)))
        XCTAssertBreak(boundary, kind: .gap, next: "Food Doesn't Fly", cycle: 0, elapsedMs: 5_000, remainingMs: 3_000)
        let food = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "homeroom", at: epoch.adding(seconds: 1230)))
        XCTAssertTape(food, title: "Food Doesn't Fly", cycle: 0, itemIndex: 2, offsetMs: 0)
    }

    func testFalloutHandoverClipsTheOldTapeAndCycleZeroHonorsStartIndex() throws {
        let lineup = try Lineup.sample()
        let v1 = WallTime(iso8601: "2024-01-01T00:00:00Z")!
        let v2 = WallTime(iso8601: "2026-06-01T00:00:00Z")!
        XCTAssertEqual(v1.unixMilliseconds, 1_704_067_200_000)
        XCTAssertEqual(v2.unixMilliseconds, 1_780_272_000_000)

        // One millisecond before version 2. Version 1's cycle is
        // (554+8) + (634+8) + (525+8) = 1737 seconds.
        let elapsed = v2.unixMilliseconds - 1 - v1.unixMilliseconds
        XCTAssertEqual(elapsed, 76_204_799_999)
        let cycleMs: Int64 = 1_737_000
        XCTAssertEqual(elapsed / cycleMs, 43_871)
        let intoCycle = elapsed % cycleMs
        XCTAssertEqual(intoCycle, 872_999)
        // Duck and Cover 554s, then the 8s gap, so Atomic Alert starts at 562s.
        let atomicStart: Int64 = 554_000 + 8_000
        XCTAssertEqual(atomicStart, 562_000)
        let offset = intoCycle - atomicStart
        XCTAssertEqual(offset, 310_999)
        let unclippedRemaining = (atomicStart + 634_000) - intoCycle
        XCTAssertEqual(unclippedRemaining, 323_001)

        let now = v2.adding(milliseconds: -1)
        let before = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "fallout-shelter", at: now))
        XCTAssertTape(
            before,
            title: "Atomic Alert",
            cycle: 43_871,
            itemIndex: 1,
            offsetMs: offset,
            remainingMs: 1,
            clipped: true
        )
        if case .tape(let tape) = before {
            XCTAssertEqual(tape.versionEffectiveAt, v1)
            XCTAssertEqual(tape.entryEnd, v2)
            XCTAssertEqual(tape.naturalEnd.unixMilliseconds - now.unixMilliseconds, unclippedRemaining)
        }

        let handed = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "fallout-shelter", at: v2))
        XCTAssertTape(handed, title: "Atomic Alert", cycle: 0, itemIndex: 1, offsetMs: 0, clipped: false)
        if case .tape(let tape) = handed {
            XCTAssertEqual(tape.versionEffectiveAt, v2)
            XCTAssertEqual(tape.versionEpoch, v2)
        }

        // Cycle 0 of version 2 starts at index 1: Atomic Alert 634s, gap 8s, Survival 525s, gap 8s.
        // The following cycle is the one that plays Duck and Cover, which cycle 0 skipped.
        let survival = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "fallout-shelter", at: v2.adding(seconds: 642)))
        XCTAssertTape(survival, title: "Survival Under Atomic Attack", cycle: 0, itemIndex: 2, offsetMs: 0)
        let duck = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "fallout-shelter", at: v2.adding(seconds: 1175)))
        XCTAssertTape(duck, title: "Duck and Cover", cycle: 1, itemIndex: 0, offsetMs: 0)
    }
}
