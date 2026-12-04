import XCTest
@testable import SpelunkrCore

final class SampleLineupTests: XCTestCase {
    private let epoch = WallTime(iso8601: "2026-01-01T00:00:00Z")!

    func testEveryChannelHasMp4TapesWithPositiveDuration() throws {
        let lineup = try Lineup.sample()
        XCTAssertEqual(lineup.gapSeconds, 8)
        let expected: [(Int, String, String, String)] = [
            (1, "holiday-spirit", "Holiday Spirit", "Christmas and holiday programming"),
            (2, "saturday-morning", "Saturday Morning", "Saturday-morning cartoon pictures"),
            (8, "primetime", "Primetime", "Network primetime recordings: sitcoms, dramas, and variety"),
            (10, "syndicate", "Syndicate", "Late-night syndicated oddities, paranormal and otherwise"),
            (11, "late-nite-local", "Late Nite Local", "Public-access oddities for the middle of the night"),
            (12, "happy-trees", "Happy Trees", "Bob Ross, The Joy of Painting"),
            (13, "computer-chronicles", "Computer Chronicles", "The PBS computing show, 1983 to 2002"),
            (14, "open-mic", "Open Mic", "Community bands and local talent"),
            (15, "library-card", "Library Card", "Kids' educational pictures: reading, neighbors, and how to get along"),
            (25, "nature-preserve", "Nature Preserve", "Long-form nature studies and films about wild places"),
            (28, "unpaid-programming", "Unpaid Programming", "Infomercials and sponsored pitches"),
            (30, "radio-active-tv", "Radio-Active TV", "Music on television: soundies and musical shorts"),
            (34, "orange-soda", "Orange Soda", "Kids' cartoons in the off-air cable style"),
            (35, "latchkey-tv", "Latchkey-TV", "After-school cartoon pictures"),
            (36, "kersplat", "Kersplat", "Kids' games, playgrounds, and obstacle courses"),
            (50, "final-frontier", "Final Frontier", "Space flight and the sky above"),
            (51, "rocket-punch", "Rocket Punch", "Robot and rocket-ship pictures, standing in for mecha that is not free to air"),
            (52, "ovatv", "OVATV", "Animated features and shorts, standing in for rental-shelf anime that is not free to air"),
            (53, "toonertia", "Toonertia", "Action-cartoon pictures, standing in for later action-anime blocks that are not free to air"),
            (54, "late-nite-swimclub", "Late Nite Swimclub", "Late-night weird cartoons for adults"),
            (55, "warp-zone", "Warp Zone", "Video games on television"),
            (95, "homeroom", "Homeroom", "Classroom guidance films from the 1950s onward"),
            (96, "mandatory-viewing", "Mandatory Viewing", "Corporate and workplace training films"),
            (97, "fallout-shelter", "Fallout Shelter", "Civil-defense and Cold War instruction"),
            (100, "dusty-trails", "Dusty Trails", "Western films"),
            (101, "gumshoe", "Gumshoe", "Crime, noir, and detective films"),
            (200, "it-came-from", "It Came From", "Drive-in science fiction and monster pictures"),
            (201, "daily-dread", "Daily Dread", "Straight horror films"),
            (202, "graveyard-shift", "Graveyard Shift", "Late-night horror features, standing in for hosted horror shows that are not free to air"),
            (203, "ray-gun", "Ray Gun", "Black-and-white science-fiction serials"),
            (204, "signpost", "Signpost", "Uncanny anthology television"),
            (205, "robot-roll-call", "Robot Roll Call", "The public-domain features associated with movie-riffing, the show itself is not free to air"),
            (300, "waku-waku", "Waku Waku", "Japanese variety and game pictures, standing in where the network shows are not free to air"),
            (301, "henshin", "Henshin", "Japanese hero and tokusatsu pictures that are free to air"),
            (302, "come-on-down", "Come On Down", "Classic game and luck shows"),
            (400, "rubber-hose", "Rubber Hose", "Pre-1940 rubber-hose cartoons"),
            (401, "meddling-kids", "Meddling Kids", "Mystery pictures, standing in for mystery cartoons that are not free to air"),
            (500, "suplex", "Suplex", "Wrestling pictures and matches that are free to air"),
            (600, "vacation-slides", "Vacation Slides", "Silent family travel film, 1930s through the 1970s"),
        ]
        XCTAssertEqual(lineup.channelsInDialOrder.count, expected.count)
        XCTAssertEqual(lineup.channelsInDialOrder.map(\.dial), expected.map(\.0))
        for (dial, id, name, theme) in expected {
            let channel = try XCTUnwrap(lineup.channel(id: id))
            XCTAssertEqual(channel.dial, dial, id)
            XCTAssertEqual(channel.name, name, id)
            XCTAssertEqual(channel.theme, theme, id)
            XCTAssertFalse(channel.versions.isEmpty, id)
            for version in channel.versions {
                XCTAssertFalse(version.items.isEmpty, id)
                for item in version.items {
                    XCTAssertGreaterThan(item.duration, 0, "\(id) \(item.title)")
                    XCTAssertTrue(item.file.lowercased().hasSuffix(".mp4"), "\(id) \(item.file)")
                    XCTAssertFalse(item.archiveID.isEmpty, id)
                    XCTAssertGreaterThan(item.downloadURL.absoluteString.count, 0, id)
                }
            }
        }
        XCTAssertEqual(try XCTUnwrap(lineup.channel(id: "homeroom")).block?.lengthSeconds, 1200)
        XCTAssertEqual(try XCTUnwrap(lineup.channel(id: "homeroom")).block?.cardSeconds, 5)
        XCTAssertNil(try XCTUnwrap(lineup.channel(id: "saturday-morning")).block)
    }

    func testThinChannelsHaveAFullShelf() throws {
        let lineup = try Lineup.sample()
        let minimum = 36
        for id in ["suplex", "kersplat", "late-nite-swimclub"] {
            let channel = try XCTUnwrap(lineup.channel(id: id))
            for version in channel.versions {
                XCTAssertGreaterThanOrEqual(version.items.count, minimum, id)
                for item in version.items {
                    XCTAssertGreaterThan(item.duration, 0, item.title)
                    XCTAssertTrue(item.file.lowercased().hasSuffix(".mp4"), item.file)
                    XCTAssertFalse(LineupTitleRules.looksLikeIdentifier(item.title), "\(id) \(item.title)")
                }
            }
        }
    }

    func testLineupTitlesAreReadableNames() throws {
        let lineup = try Lineup.sample()
        for channel in lineup.channelsInDialOrder {
            for version in channel.versions {
                for item in version.items {
                    XCTAssertFalse(
                        LineupTitleRules.looksLikeIdentifier(item.title),
                        "\(channel.id) title \(item.title) looks like an archive identifier"
                    )
                }
            }
        }
    }

    func testSaturdayMorningCountsTheRealGap() throws {
        let lineup = try Lineup.sample()
        let channel = try XCTUnwrap(lineup.channel(id: "saturday-morning"))
        let tapes = channel.versions[0].items
        XCTAssertEqual(tapes[0].title, "The Skeleton Dance")
        XCTAssertEqual(tapes[0].duration, 331)
        XCTAssertEqual(tapes[1].title, "The Karnival Kid")

        // Skeleton Dance is 331 seconds. The 8 second gap means the next cartoon starts at 339s.
        let atEnd = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "saturday-morning", at: epoch.adding(seconds: 331)))
        XCTAssertBreak(atEnd, kind: .gap, next: "The Karnival Kid", cycle: 0, elapsedMs: 0, remainingMs: 8_000, clipped: false)
        let next = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "saturday-morning", at: epoch.adding(seconds: 339)))
        XCTAssertTape(next, title: "The Karnival Kid", cycle: 0, itemIndex: 1, offsetMs: 0)

        let cycle = tapes.reduce(0) { $0 + $1.duration + lineup.gapSeconds }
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

    func testFalloutHandoverClipsTheRunningEntryAtTheNextVersion() throws {
        let lineup = try Lineup.sample()
        let channel = try XCTUnwrap(lineup.channel(id: "fallout-shelter"))
        XCTAssertEqual(channel.versions.count, 2)
        let v1 = channel.versions[0]
        let v2 = channel.versions[1]
        XCTAssertEqual(v1.effectiveAt, WallTime(iso8601: "2024-01-01T00:00:00Z"))
        XCTAssertEqual(v1.epoch, WallTime(iso8601: "2024-01-01T00:00:00Z"))
        XCTAssertEqual(v1.startIndex, 0)
        XCTAssertEqual(v2.effectiveAt, WallTime(iso8601: "2026-06-01T00:00:00Z"))
        XCTAssertEqual(v2.epoch, WallTime(iso8601: "2026-06-01T00:00:00Z"))
        XCTAssertEqual(v2.startIndex, 1)
        XCTAssertEqual(v1.items.map(\.archiveID), v2.items.map(\.archiveID))
        XCTAssertEqual(v1.items[0].title, "Duck and Cover")
        XCTAssertEqual(v1.items[1].title, "Atomic Alert")
        XCTAssertEqual(v1.items[2].title, "Survival Under Atomic Attack")
        XCTAssertGreaterThan(v1.items.count, 3)

        let instant = v2.effectiveAt.adding(milliseconds: -1)
        let before = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "fallout-shelter", at: instant))
        switch before {
        case .tape(let tape):
            XCTAssertTrue(tape.clipped)
            XCTAssertEqual(tape.remainingMilliseconds, 1)
            XCTAssertEqual(tape.entryEnd, v2.effectiveAt)
            XCTAssertEqual(tape.versionEffectiveAt, v1.effectiveAt)
        case .interstitial(let slot):
            XCTAssertTrue(slot.clipped)
            XCTAssertEqual(slot.remainingMilliseconds, 1)
            XCTAssertEqual(slot.entryEnd, v2.effectiveAt)
            XCTAssertEqual(slot.versionEffectiveAt, v1.effectiveAt)
        case .offAir:
            XCTFail("version 1 is on the air one millisecond before version 2")
        }

        let handed = try XCTUnwrap(Schedule.airing(lineup: lineup, channelID: "fallout-shelter", at: v2.effectiveAt))
        XCTAssertTape(
            handed,
            title: v2.items[v2.startIndex].title,
            cycle: 0,
            itemIndex: v2.startIndex,
            offsetMs: 0,
            clipped: false
        )
        if case .tape(let tape) = handed {
            XCTAssertEqual(tape.versionEffectiveAt, v2.effectiveAt)
            XCTAssertEqual(tape.versionEpoch, v2.epoch)
        }
    }
}

enum LineupTitleRules {
    /// True when a guide title is still a file stem or archive identifier.
    static func looksLikeIdentifier(_ title: String) -> Bool {
        let text = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.contains(where: \.isLetter) else { return true }
        if text.range(of: #"^\d{3,}"#, options: .regularExpression) != nil { return true }
        let withoutDecades = text.replacingOccurrences(of: #"\d{4}s"#, with: "", options: .regularExpression)
        if withoutDecades.range(of: #"[A-Za-z]\d{2,}"#, options: .regularExpression) != nil { return true }
        if withoutDecades.range(of: #"\d{2,}[A-Za-z]"#, options: .regularExpression) != nil { return true }
        if !text.contains(" "), text.contains("-") {
            let slug = text.contains(where: \.isNumber) || text.filter { $0 == "-" }.count >= 2 || text == text.lowercased()
            if slug { return true }
        }
        if !text.contains(" "), text.range(of: #"[a-z][A-Z]"#, options: .regularExpression) != nil {
            return true
        }
        if !text.contains(" "), text.contains(where: \.isNumber), text.contains(where: \.isLetter) {
            return true
        }
        // A catalog number such as 000257 or 10979, even when a label sits beside it.
        if text.range(of: #"\d{5,}"#, options: .regularExpression) != nil { return true }
        let words = text.split { !$0.isLetter && !$0.isNumber }
        if words.contains(where: { word in word.allSatisfy(\.isNumber) && word.count >= 5 }) { return true }
        if !text.contains(" "), text.count >= 8, text == text.uppercased() { return true }
        if !text.contains(" "), text.count >= 10, text == text.lowercased() { return true }
        return false
    }
}
