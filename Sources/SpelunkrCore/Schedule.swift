import Foundation

/// What a channel is doing at one wall-clock instant.
public enum AirSlot: Equatable, Sendable, CustomStringConvertible {
    case tape(TapeSlot)
    case interstitial(InterstitialSlot)
    case offAir(OffAirSlot)

    public var description: String {
        switch self {
        case .tape(let slot):
            return "tape \(slot.item.title) cycle \(slot.cycle) offset \(slot.offsetMilliseconds) ms media \(slot.mediaTimeMilliseconds) ms remaining \(slot.remainingMilliseconds) ms clipped \(slot.clipped)"
        case .interstitial(let slot):
            return "\(slot.kind) cycle \(slot.cycle) elapsed \(slot.elapsedMilliseconds) ms remaining \(slot.remainingMilliseconds) ms next \(slot.nextItem.title) clipped \(slot.clipped)"
        case .offAir(let slot):
            return "off air until \(slot.startsAt.unixMilliseconds), then \(slot.firstItem.title)"
        }
    }
}

/// A tape that is on the air.
public struct TapeSlot: Equatable, Sendable {
    public let channelID: String
    public let dial: Int
    public let versionIndex: Int
    public let versionEffectiveAt: WallTime
    public let versionEpoch: WallTime
    /// Zero is the partial cycle that begins at `startIndex`. Later cycles are 1, 2, …
    public let cycle: Int64
    public let itemIndex: Int
    public let item: Tape
    /// Milliseconds from the start of this airing, not including `inS`.
    public let offsetMilliseconds: Int64
    /// Where the player should be in the file: `inS` plus the offset, in milliseconds.
    public let mediaTimeMilliseconds: Int64
    public let entryStart: WallTime
    /// When this airing ends. Earlier than `naturalEnd` when a newer version cuts it off.
    public let entryEnd: WallTime
    public let naturalEnd: WallTime
    public let remainingMilliseconds: Int64
    public let clipped: Bool

    public var offsetSeconds: TimeInterval { TimeInterval(offsetMilliseconds) / 1_000 }
    public var mediaTimeSeconds: TimeInterval { TimeInterval(mediaTimeMilliseconds) / 1_000 }
}

/// A break that counts as airtime: the normal gap, or a shorter "up next" card inside a block.
public struct InterstitialSlot: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case gap
        case upNext
    }

    public let kind: Kind
    public let channelID: String
    public let dial: Int
    public let versionIndex: Int
    public let versionEffectiveAt: WallTime
    public let versionEpoch: WallTime
    public let cycle: Int64
    public let elapsedMilliseconds: Int64
    public let remainingMilliseconds: Int64
    public let entryStart: WallTime
    public let entryEnd: WallTime
    public let naturalEnd: WallTime
    public let clipped: Bool
    public let nextItemIndex: Int
    public let nextItem: Tape
}

/// The version's cycle 0 has not started. Nothing from this version is on the air yet.
public struct OffAirSlot: Equatable, Sendable {
    public let channelID: String
    public let dial: Int
    public let versionIndex: Int
    public let versionEffectiveAt: WallTime
    public let startsAt: WallTime
    public let firstItemIndex: Int
    public let firstItem: Tape
}

/// The live schedule.
///
/// Pick the newest version whose `effectiveAt` is at or before now. If every version is still
/// in the future, use the oldest. From that version's epoch, cycle 0 plays the tail of the list
/// that begins at `startIndex`. Each later cycle plays the whole list. Every tape is followed by
/// a break, including the last tape of a cycle, and that break is part of the airtime.
/// A newer version ends the current tape or break early, at the newer version's `effectiveAt`.
public enum Schedule {
    public static func airing(lineup: Lineup, channelID: String, at now: WallTime) -> AirSlot? {
        guard let channel = lineup.channel(id: channelID) else { return nil }
        return airing(channel: channel, gapSeconds: lineup.gapSeconds(for: channel), at: now)
    }

    public static func airing(channel: Channel, gapSeconds: Int, at now: WallTime) -> AirSlot {
        precondition(gapSeconds >= 0, "Gap must be zero or more seconds")
        let active = selectVersion(channel, at: now)
        let version = active.version
        let firstIndex = version.startIndex
        if now.unixMilliseconds < version.epoch.unixMilliseconds {
            return .offAir(OffAirSlot(
                channelID: channel.id,
                dial: channel.dial,
                versionIndex: active.index,
                versionEffectiveAt: version.effectiveAt,
                startsAt: version.epoch,
                firstItemIndex: firstIndex,
                firstItem: version.items[firstIndex]
            ))
        }

        let head = spans(
            indices: Array(firstIndex..<version.items.count),
            items: version.items,
            gapSeconds: gapSeconds,
            block: channel.block
        )
        let full = spans(
            indices: Array(version.items.indices),
            items: version.items,
            gapSeconds: gapSeconds,
            block: channel.block
        )
        let headLength = length(of: head)
        let fullLength = length(of: full)
        precondition(headLength > 0 && fullLength > 0, "Channel \(channel.id) has no airtime")

        let elapsed = now.unixMilliseconds - version.epoch.unixMilliseconds
        let cycle: Int64
        let intoCycle: Int64
        let table: [ScheduleSpan]
        let cycleStart: Int64
        if elapsed < headLength {
            cycle = 0
            intoCycle = elapsed
            table = head
            cycleStart = version.epoch.unixMilliseconds
        } else {
            let afterHead = elapsed - headLength
            let laps = afterHead / fullLength
            cycle = 1 + laps
            intoCycle = afterHead % fullLength
            table = full
            cycleStart = version.epoch.unixMilliseconds + headLength + laps * fullLength
        }

        guard let span = table.first(where: { intoCycle >= $0.startMs && intoCycle < $0.startMs + $0.durationMs }) else {
            preconditionFailure("No span contains offset \(intoCycle) ms on \(channel.id)")
        }

        let entryStartMs = cycleStart + span.startMs
        let naturalEndMs = entryStartMs + span.durationMs
        var entryEndMs = naturalEndMs
        var clipped = false
        if let clipAt = active.clipAt, clipAt < naturalEndMs {
            entryEndMs = clipAt
            clipped = true
        }
        let entryStart = WallTime(unixMilliseconds: entryStartMs)
        let entryEnd = WallTime(unixMilliseconds: entryEndMs)
        let naturalEnd = WallTime(unixMilliseconds: naturalEndMs)
        let offset = now.unixMilliseconds - entryStartMs
        let remaining = entryEndMs - now.unixMilliseconds

        switch span.body {
        case .tape(let itemIndex):
            let item = version.items[itemIndex]
            return .tape(TapeSlot(
                channelID: channel.id,
                dial: channel.dial,
                versionIndex: active.index,
                versionEffectiveAt: version.effectiveAt,
                versionEpoch: version.epoch,
                cycle: cycle,
                itemIndex: itemIndex,
                item: item,
                offsetMilliseconds: offset,
                mediaTimeMilliseconds: Int64(item.inS) * 1_000 + offset,
                entryStart: entryStart,
                entryEnd: entryEnd,
                naturalEnd: naturalEnd,
                remainingMilliseconds: remaining,
                clipped: clipped
            ))
        case .gap(let nextItemIndex):
            return .interstitial(makeInterstitial(
                kind: .gap,
                channel: channel,
                active: active,
                cycle: cycle,
                offset: offset,
                remaining: remaining,
                entryStart: entryStart,
                entryEnd: entryEnd,
                naturalEnd: naturalEnd,
                clipped: clipped,
                nextItemIndex: nextItemIndex
            ))
        case .upNext(let nextItemIndex):
            return .interstitial(makeInterstitial(
                kind: .upNext,
                channel: channel,
                active: active,
                cycle: cycle,
                offset: offset,
                remaining: remaining,
                entryStart: entryStart,
                entryEnd: entryEnd,
                naturalEnd: naturalEnd,
                clipped: clipped,
                nextItemIndex: nextItemIndex
            ))
        }
    }

    private static func makeInterstitial(
        kind: InterstitialSlot.Kind,
        channel: Channel,
        active: ActiveVersion,
        cycle: Int64,
        offset: Int64,
        remaining: Int64,
        entryStart: WallTime,
        entryEnd: WallTime,
        naturalEnd: WallTime,
        clipped: Bool,
        nextItemIndex: Int
    ) -> InterstitialSlot {
        InterstitialSlot(
            kind: kind,
            channelID: channel.id,
            dial: channel.dial,
            versionIndex: active.index,
            versionEffectiveAt: active.version.effectiveAt,
            versionEpoch: active.version.epoch,
            cycle: cycle,
            elapsedMilliseconds: offset,
            remainingMilliseconds: remaining,
            entryStart: entryStart,
            entryEnd: entryEnd,
            naturalEnd: naturalEnd,
            clipped: clipped,
            nextItemIndex: nextItemIndex,
            nextItem: active.version.items[nextItemIndex]
        )
    }

    private struct ActiveVersion {
        var index: Int
        var version: ChannelVersion
        var clipAt: Int64?
    }

    /// Newest version with `effectiveAt <= now`. If none qualify, the oldest.
    /// The clip instant is the next version's `effectiveAt`, when there is one.
    private static func selectVersion(_ channel: Channel, at now: WallTime) -> ActiveVersion {
        var chosen = 0
        for (index, version) in channel.versions.enumerated() {
            if version.effectiveAt.unixMilliseconds <= now.unixMilliseconds {
                chosen = index
            }
        }
        let clipAt: Int64?
        if chosen + 1 < channel.versions.count {
            clipAt = channel.versions[chosen + 1].effectiveAt.unixMilliseconds
        } else {
            clipAt = nil
        }
        return ActiveVersion(index: chosen, version: channel.versions[chosen], clipAt: clipAt)
    }
}

private struct ScheduleSpan {
    enum Body {
        case tape(itemIndex: Int)
        case gap(nextItemIndex: Int)
        case upNext(nextItemIndex: Int)
    }

    var body: Body
    var startMs: Int64
    var durationMs: Int64
}

/// Build one cycle. The break after the last tape leads into item 0 of the following cycle,
/// which always restarts at the beginning of the list, not at `startIndex`.
private func spans(indices: [Int], items: [Tape], gapSeconds: Int, block: BlockSchedule?) -> [ScheduleSpan] {
    var built: [ScheduleSpan] = []
    var cursor: Int64 = 0
    var blockTotal: Int64 = 0
    let gapMs = Int64(gapSeconds) * 1_000
    let cardMs = Int64(block?.cardSeconds ?? 0) * 1_000
    let blockLimit = Int64(block?.lengthSeconds ?? 0) * 1_000

    for (ordinal, itemIndex) in indices.enumerated() {
        let videoMs = Int64(items[itemIndex].duration) * 1_000
        built.append(ScheduleSpan(body: .tape(itemIndex: itemIndex), startMs: cursor, durationMs: videoMs))
        cursor += videoMs

        let isLast = ordinal == indices.count - 1
        let nextItemIndex = ordinal + 1 < indices.count ? indices[ordinal + 1] : 0
        let breakMs: Int64
        let body: ScheduleSpan.Body
        if block != nil {
            blockTotal += videoMs
            if isLast || blockTotal >= blockLimit {
                breakMs = gapMs
                body = .gap(nextItemIndex: nextItemIndex)
                blockTotal = 0
            } else {
                breakMs = cardMs
                body = .upNext(nextItemIndex: nextItemIndex)
                blockTotal += cardMs
            }
        } else {
            breakMs = gapMs
            body = .gap(nextItemIndex: nextItemIndex)
        }
        if breakMs > 0 {
            built.append(ScheduleSpan(body: body, startMs: cursor, durationMs: breakMs))
            cursor += breakMs
        }
    }
    return built
}

private func length(of spans: [ScheduleSpan]) -> Int64 {
    guard let last = spans.last else { return 0 }
    return last.startMs + last.durationMs
}
