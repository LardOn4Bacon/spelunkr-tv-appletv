import XCTest
@testable import SpelunkrCore

enum Fixture {
    static func tape(_ title: String, seconds: Int, inS: Int = 0) -> Tape {
        Tape(archiveID: title, file: "\(title).mp4", duration: seconds, inS: inS, title: title)
    }

    static func channel(
        id: String = "ch",
        dial: Int = 1,
        items: [Tape],
        startIndex: Int = 0,
        epoch: Int64 = 0,
        effectiveAt: Int64? = nil,
        gapSeconds: Int? = nil,
        block: BlockSchedule? = nil,
        versions: [ChannelVersion]? = nil
    ) -> Channel {
        let resolved = versions ?? [
            ChannelVersion(
                effectiveAt: WallTime(unixMilliseconds: effectiveAt ?? epoch),
                epoch: WallTime(unixMilliseconds: epoch),
                startIndex: startIndex,
                items: items
            ),
        ]
        return Channel(
            id: id,
            dial: dial,
            name: id,
            theme: "test",
            gapSeconds: gapSeconds,
            block: block,
            versions: resolved
        )
    }
}

func XCTAssertTape(
    _ slot: AirSlot,
    title: String,
    cycle: Int64,
    itemIndex: Int,
    offsetMs: Int64,
    mediaMs: Int64? = nil,
    remainingMs: Int64? = nil,
    clipped: Bool? = nil,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    guard case .tape(let tape) = slot else {
        XCTFail("expected tape \(title), got \(slot)", file: file, line: line)
        return
    }
    XCTAssertEqual(tape.item.title, title, "title", file: file, line: line)
    XCTAssertEqual(tape.cycle, cycle, "cycle", file: file, line: line)
    XCTAssertEqual(tape.itemIndex, itemIndex, "item index", file: file, line: line)
    XCTAssertEqual(tape.offsetMilliseconds, offsetMs, "offset", file: file, line: line)
    let expectedMedia = mediaMs ?? (Int64(tape.item.inS) * 1_000 + offsetMs)
    XCTAssertEqual(tape.mediaTimeMilliseconds, expectedMedia, "media time", file: file, line: line)
    if let remainingMs {
        XCTAssertEqual(tape.remainingMilliseconds, remainingMs, "remaining", file: file, line: line)
    }
    if let clipped {
        XCTAssertEqual(tape.clipped, clipped, "clipped", file: file, line: line)
    }
}

func XCTAssertBreak(
    _ slot: AirSlot,
    kind: InterstitialSlot.Kind,
    next: String,
    cycle: Int64,
    elapsedMs: Int64,
    remainingMs: Int64,
    clipped: Bool? = nil,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    guard case .interstitial(let breakSlot) = slot else {
        XCTFail("expected \(kind) before \(next), got \(slot)", file: file, line: line)
        return
    }
    XCTAssertEqual(breakSlot.kind, kind, "kind", file: file, line: line)
    XCTAssertEqual(breakSlot.nextItem.title, next, "next", file: file, line: line)
    XCTAssertEqual(breakSlot.cycle, cycle, "cycle", file: file, line: line)
    XCTAssertEqual(breakSlot.elapsedMilliseconds, elapsedMs, "elapsed", file: file, line: line)
    XCTAssertEqual(breakSlot.remainingMilliseconds, remainingMs, "remaining", file: file, line: line)
    if let clipped {
        XCTAssertEqual(breakSlot.clipped, clipped, "clipped", file: file, line: line)
    }
}

func air(_ channel: Channel, gap: Int, at milliseconds: Int64) -> AirSlot {
    Schedule.airing(channel: channel, gapSeconds: gap, at: WallTime(unixMilliseconds: milliseconds))
}
