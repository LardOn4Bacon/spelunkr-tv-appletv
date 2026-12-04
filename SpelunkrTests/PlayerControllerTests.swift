import XCTest
@testable import Spelunkr

@MainActor
final class PlayerControllerTests: XCTestCase {
    func testLaunchRequestsTheTapeAndSeekOffset() {
        let clock = ClockBox(0)
        let controller = PlayerController(lineup: lineup(), now: { clock.now() })
        guard case .tuning(let request) = controller.phase else {
            return XCTFail("expected a tune, got \(controller.phase)")
        }
        XCTAssertEqual(request.title, "Alpha")
        XCTAssertEqual(request.seekSeconds, 3, accuracy: 0.001)
        XCTAssertEqual(request.url.absoluteString, "https://archive.org/download/alpha/alpha.mp4")
        XCTAssertEqual(controller.channel.dialLabel, "04")
        XCTAssertEqual(controller.channel.name, "First")
    }

    func testBreakCardLastsTheScheduledGap() {
        let clock = ClockBox(0)
        let controller = PlayerController(lineup: lineup(), now: { clock.now() })
        clock.milliseconds = 100_000
        controller.sync(playerMediaSeconds: nil)
        guard case .bumper(let card) = controller.phase else {
            return XCTFail("expected a break, got \(controller.phase)")
        }
        XCTAssertEqual(card.nextTitle, "Beta")
        XCTAssertEqual(card.remainingSeconds, 10, accuracy: 0.001)
        XCTAssertNil(controller.playbackRequest)

        clock.milliseconds = 104_000
        controller.sync(playerMediaSeconds: nil)
        guard case .bumper(let later) = controller.phase else {
            return XCTFail("expected the break to still be up, got \(controller.phase)")
        }
        XCTAssertEqual(later.remainingSeconds, 6, accuracy: 0.001)
        XCTAssertEqual(later.nextTitle, "Beta")

        clock.milliseconds = 110_000
        controller.sync(playerMediaSeconds: nil)
        guard case .tuning(let next) = controller.phase else {
            return XCTFail("expected the next tape, got \(controller.phase)")
        }
        XCTAssertEqual(next.title, "Beta")
        XCTAssertEqual(next.seekSeconds, 0, accuracy: 0.001)
    }

    func testChannelUpAndDownWrap() {
        let clock = ClockBox(0)
        let controller = PlayerController(lineup: lineup(), now: { clock.now() })
        XCTAssertEqual(controller.channel.name, "First")

        controller.channelUp()
        XCTAssertEqual(controller.channel.name, "Second")
        XCTAssertEqual(controller.channel.dialLabel, "09")
        guard case .tuning(let second) = controller.phase else {
            return XCTFail("expected second channel tape, got \(controller.phase)")
        }
        XCTAssertEqual(second.title, "Gamma")

        controller.channelUp()
        XCTAssertEqual(controller.channel.dialLabel, "100")
        XCTAssertEqual(controller.channel.name, "Third")

        controller.channelUp()
        XCTAssertEqual(controller.channel.name, "First")

        controller.channelDown()
        XCTAssertEqual(controller.channel.name, "Third")
        controller.channelDown()
        XCTAssertEqual(controller.channel.name, "Second")
        controller.channelDown()
        XCTAssertEqual(controller.channel.name, "First")
    }

    func testAFailedLoadRetriesBeforeTheErrorCard() {
        let clock = ClockBox(0)
        let controller = PlayerController(lineup: lineup(), now: { clock.now() })
        guard case .tuning(let first) = controller.phase else {
            return XCTFail("expected the first load, got \(controller.phase)")
        }
        controller.noteFailure()
        guard case .tuning(let waiting) = controller.phase else {
            return XCTFail("the first failure should stay on the tuning slate, got \(controller.phase)")
        }
        XCTAssertEqual(waiting.attempt, 1)
        XCTAssertEqual(waiting.loadGeneration, first.loadGeneration)
        XCTAssertEqual(waiting.title, "Alpha")

        clock.milliseconds = 1_999
        controller.sync(playerMediaSeconds: nil)
        guard case .tuning(let held) = controller.phase else {
            return XCTFail("the retry should wait out its gap, got \(controller.phase)")
        }
        XCTAssertEqual(held.loadGeneration, first.loadGeneration)

        clock.milliseconds = 2_000
        controller.sync(playerMediaSeconds: nil)
        guard case .tuning(let retried) = controller.phase else {
            return XCTFail("expected a fresh load of the same tape, got \(controller.phase)")
        }
        XCTAssertEqual(retried.loadGeneration, first.loadGeneration + 1)
        XCTAssertEqual(retried.title, "Alpha")
    }

    func testFailedTapeStaysOnTheErrorUntilTheNextEntry() {
        let clock = ClockBox(0)
        let controller = PlayerController(lineup: lineup(), now: { clock.now() })
        controller.noteFailure()
        controller.noteFailure()
        controller.noteFailure()
        guard case .failed(let card) = controller.phase else {
            return XCTFail("expected an error card after three failures, got \(controller.phase)")
        }
        XCTAssertEqual(card.tapeTitle, "Alpha")
        XCTAssertEqual(card.nextTitle, "Beta")
        XCTAssertNil(controller.playbackRequest)

        clock.milliseconds = 50_000
        controller.sync(playerMediaSeconds: nil)
        guard case .failed(let still) = controller.phase else {
            return XCTFail("the failed tape should stay up until its slot ends, got \(controller.phase)")
        }
        XCTAssertEqual(still.tapeTitle, "Alpha")

        clock.milliseconds = 110_000
        controller.sync(playerMediaSeconds: nil)
        guard case .tuning(let next) = controller.phase else {
            return XCTFail("expected the next tape at its start, got \(controller.phase)")
        }
        XCTAssertEqual(next.title, "Beta")
        XCTAssertEqual(next.seekSeconds, 0, accuracy: 0.001)
    }

    func testDriftWatchdogReseeksOnlyPastEightSecondsAndOnlyEveryTen() {
        let clock = ClockBox(0)
        let controller = PlayerController(lineup: longTape(), now: { clock.now() })
        controller.noteReady()
        guard case .playing(let started) = controller.phase else {
            return XCTFail("expected playback, got \(controller.phase)")
        }
        XCTAssertEqual(started.seekGeneration, 1)

        clock.milliseconds = 10_000
        controller.sync(playerMediaSeconds: 18)
        guard case .playing(let held) = controller.phase else {
            return XCTFail("expected to keep playing, got \(controller.phase)")
        }
        XCTAssertEqual(held.seekGeneration, 1, "8 seconds of drift stays put")

        clock.milliseconds = 20_000
        controller.sync(playerMediaSeconds: 100)
        guard case .playing(let corrected) = controller.phase else {
            return XCTFail("expected a re-seek, got \(controller.phase)")
        }
        XCTAssertEqual(corrected.seekGeneration, 2)
        XCTAssertEqual(corrected.seekSeconds, 20, accuracy: 0.001)
        XCTAssertEqual(corrected.loadGeneration, started.loadGeneration)
    }

    func testClockSkewReseeksWhenTheScheduleMovesMoreThanEightSeconds() {
        let clock = ClockBox(0)
        let controller = PlayerController(lineup: longTape(), now: { clock.now() })
        controller.noteReady()
        controller.applyClockSkew(30)
        controller.sync(playerMediaSeconds: 0)
        guard case .playing(let request) = controller.phase else {
            return XCTFail("expected playback, got \(controller.phase)")
        }
        XCTAssertEqual(request.seekSeconds, 30, accuracy: 0.001)
        XCTAssertEqual(request.seekGeneration, 2)
    }

    func testLastChannelSwapsBackAndAnUnknownDialStaysPut() {
        let clock = ClockBox(0)
        let controller = PlayerController(lineup: lineup(), now: { clock.now() })
        XCTAssertFalse(controller.jumpToLastChannel())
        XCTAssertEqual(controller.channel.name, "First")
        XCTAssertFalse(controller.tune(dial: 999))
        XCTAssertEqual(controller.channel.name, "First")

        controller.channelUp()
        XCTAssertEqual(controller.channel.name, "Second")
        XCTAssertTrue(controller.jumpToLastChannel())
        XCTAssertEqual(controller.channel.name, "First")
        XCTAssertTrue(controller.jumpToLastChannel())
        XCTAssertEqual(controller.channel.name, "Second")

        XCTAssertTrue(controller.tune(dial: 100))
        XCTAssertEqual(controller.channel.name, "Third")
        XCTAssertTrue(controller.tune(channelID: "first"))
        XCTAssertEqual(controller.channel.name, "First")
        XCTAssertEqual(controller.lastChannelID, "third")
    }

    func testSampleLineupTunesSaturdayMorningAtItsEpoch() throws {
        let lineup = try Lineup.sample()
        let epoch = try XCTUnwrap(WallTime(iso8601: "2026-01-01T00:00:00Z")).unixMilliseconds
        let clock = ClockBox(epoch)
        let controller = PlayerController(lineup: lineup, now: { clock.now() })
        XCTAssertEqual(controller.channel.dial, 1)
        XCTAssertEqual(controller.channel.name, "Holiday Spirit")
        XCTAssertTrue(controller.tune(channelID: "saturday-morning"))
        XCTAssertEqual(controller.channel.dial, 2)
        XCTAssertEqual(controller.channel.dialLabel, "02")
        XCTAssertEqual(controller.channel.name, "Saturday Morning")
        guard case .tuning(let request) = controller.phase else {
            return XCTFail("expected the first cartoon, got \(controller.phase)")
        }
        XCTAssertEqual(request.title, "The Skeleton Dance")
        XCTAssertEqual(request.seekSeconds, 0, accuracy: 0.001)
        XCTAssertTrue(request.url.absoluteString.contains("the-skeleton-dance_1929.ia.mp4"))

        clock.milliseconds = epoch + 331_000
        controller.sync(playerMediaSeconds: nil)
        guard case .bumper(let card) = controller.phase else {
            return XCTFail("expected the break after Skeleton Dance, got \(controller.phase)")
        }
        XCTAssertEqual(card.nextTitle, "The Karnival Kid")
        XCTAssertEqual(card.remainingSeconds, 8, accuracy: 0.001)
    }

    func testArchiveDateWithinTwoSecondsOfTheMidpointIsIgnored() throws {
        let url = try XCTUnwrap(URL(string: "https://archive.org/"))
        let sent = Date(timeIntervalSince1970: 1_000)
        let received = Date(timeIntervalSince1970: 1_010)
        let close = try XCTUnwrap(HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Date": "Thu, 01 Jan 1970 00:16:47 GMT"]
        ))
        XCTAssertEqual(ArchiveClock.skew(from: close, sent: sent, received: received), 0)

        let far = try XCTUnwrap(HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: ["Date": "Thu, 01 Jan 1970 00:16:50 GMT"]
        ))
        XCTAssertEqual(ArchiveClock.skew(from: far, sent: sent, received: received), 5)
    }

    func testLaunchRestoresTheRememberedChannelAndSavesTunes() {
        var saved: [String] = []
        let restored = PlayerController(
            lineup: lineup(),
            now: { WallTime(unixMilliseconds: 0) },
            startingChannelID: "third",
            remember: { saved.append($0) }
        )
        XCTAssertEqual(restored.channel.name, "Third")
        XCTAssertEqual(restored.channel.dial, 100)
        XCTAssertEqual(saved, ["third"])
        guard case .tuning = restored.phase else {
            return XCTFail("a restored channel still opens on the tuning slate, got \(restored.phase)")
        }

        restored.channelDown()
        XCTAssertEqual(restored.channel.name, "Second")
        XCTAssertEqual(saved, ["third", "second"])
        guard case .tuning = restored.phase else {
            return XCTFail("a channel change opens on the tuning slate, got \(restored.phase)")
        }
    }

    private func lineup() -> Lineup {
        Lineup(gapSeconds: 10, channels: [
            channel(id: "first", dial: 4, name: "First", title: "Alpha", seconds: 100, inS: 3, archive: "alpha"),
            channel(id: "second", dial: 9, name: "Second", title: "Gamma", seconds: 40, inS: 0, archive: "gamma"),
            channel(id: "third", dial: 100, name: "Third", title: "Delta", seconds: 20, inS: 0, archive: "delta"),
        ])
    }

    private func longTape() -> Lineup {
        Lineup(gapSeconds: 0, channels: [
            channel(id: "only", dial: 1, name: "Only", title: "Long", seconds: 1_000, inS: 0, archive: "long"),
        ])
    }

    private func channel(
        id: String,
        dial: Int,
        name: String,
        title: String,
        seconds: Int,
        inS: Int,
        archive: String
    ) -> Channel {
        Channel(
            id: id,
            dial: dial,
            name: name,
            theme: "test",
            versions: [
                ChannelVersion(
                    effectiveAt: WallTime(unixMilliseconds: 0),
                    epoch: WallTime(unixMilliseconds: 0),
                    startIndex: 0,
                    items: [
                        Tape(archiveID: archive, file: "\(archive).mp4", duration: seconds, inS: inS, title: title),
                        Tape(archiveID: "beta", file: "beta.mp4", duration: 50, title: "Beta"),
                    ]
                ),
            ]
        )
    }
}

private final class ClockBox {
    var milliseconds: Int64
    init(_ milliseconds: Int64) { self.milliseconds = milliseconds }
    func now() -> WallTime { WallTime(unixMilliseconds: milliseconds) }
}
