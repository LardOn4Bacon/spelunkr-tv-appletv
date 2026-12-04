import Foundation
import SpelunkrCore

/// How much of the schedule the guide shows at once.
enum GuideZoom: Int, Equatable, CaseIterable {
    case oneHour = 1
    case threeHours = 3
    case sixHours = 6

    var milliseconds: Int64 { Int64(rawValue) * 3_600_000 }

    /// Recovered tick spacing: 15 minutes at 1 hour, 30 minutes at 3 hours, an hour otherwise.
    var tickMilliseconds: Int64 {
        switch self {
        case .oneHour:
            return 15 * 60 * 1_000
        case .threeHours:
            return 30 * 60 * 1_000
        case .sixHours:
            return 60 * 60 * 1_000
        }
    }
}

/// A half-hour-aligned slice of the schedule.
struct GuideWindow: Equatable {
    static let halfHourMs: Int64 = 30 * 60 * 1_000
    static let lookaheadMs: Int64 = 24 * 3_600_000

    var start: WallTime
    var zoom: GuideZoom

    var end: WallTime { start.adding(milliseconds: zoom.milliseconds) }

    /// The guide opens on the half hour that contains now.
    static func floorToHalfHour(_ time: WallTime) -> WallTime {
        let size = halfHourMs
        var quotient = time.unixMilliseconds / size
        let remainder = time.unixMilliseconds % size
        if remainder < 0 {
            quotient -= 1
        }
        return WallTime(unixMilliseconds: quotient * size)
    }

    static func opening(at now: WallTime, zoom: GuideZoom = .threeHours) -> GuideWindow {
        GuideWindow(start: floorToHalfHour(now), zoom: zoom).clamped(to: now)
    }

    /// Header columns stay on the half hour at every zoom.
    func columnMarks() -> [WallTime] {
        marks(every: Self.halfHourMs)
    }

    func tickMarks() -> [WallTime] {
        marks(every: zoom.tickMilliseconds)
    }

    /// Where "now" sits in the window, or nil when the window has paged away from it.
    func nowFraction(_ now: WallTime) -> Double? {
        let span = zoom.milliseconds
        guard span > 0 else { return nil }
        let offset = now.unixMilliseconds - start.unixMilliseconds
        guard offset >= 0, offset <= span else { return nil }
        return Double(offset) / Double(span)
    }

    func shifted(byHalfHours delta: Int, now: WallTime) -> GuideWindow {
        let moved = start.adding(milliseconds: Int64(delta) * Self.halfHourMs)
        return GuideWindow(start: moved, zoom: zoom).clamped(to: now)
    }

    func zoomed(to newZoom: GuideZoom, now: WallTime) -> GuideWindow {
        GuideWindow(start: start, zoom: newZoom).clamped(to: now)
    }

    /// The window starts at the current half hour and its end never passes 24 hours ahead.
    func clamped(to now: WallTime) -> GuideWindow {
        let earliest = Self.floorToHalfHour(now).unixMilliseconds
        let latestEnd = now.unixMilliseconds + Self.lookaheadMs
        var startMs = start.unixMilliseconds
        if startMs < earliest {
            startMs = earliest
        }
        if startMs + zoom.milliseconds > latestEnd {
            startMs = latestEnd - zoom.milliseconds
        }
        if startMs < earliest {
            startMs = earliest
        }
        let aligned = Self.floorToHalfHour(WallTime(unixMilliseconds: startMs)).unixMilliseconds
        if aligned >= earliest, aligned + zoom.milliseconds <= latestEnd {
            startMs = aligned
        }
        return GuideWindow(start: WallTime(unixMilliseconds: startMs), zoom: zoom)
    }

    private func marks(every step: Int64) -> [WallTime] {
        guard step > 0 else { return [] }
        var marks: [WallTime] = []
        var cursor = start.unixMilliseconds
        let limit = end.unixMilliseconds
        while cursor < limit {
            marks.append(WallTime(unixMilliseconds: cursor))
            cursor += step
        }
        return marks
    }
}

/// One tape on the guide, with the following break folded into its block.
struct GuideProgram: Equatable, Identifiable {
    var id: String
    var channelID: String
    var title: String
    /// Real schedule start, which may sit before the window.
    var startsAt: WallTime
    /// Tape end plus the following break, which may sit after the window.
    var endsAt: WallTime
    /// Left edge of the visible slice, as a fraction of the window.
    var fractionX: Double
    var fractionWidth: Double
}

enum GuideLayout {
    /// Tapes whose on-air block overlaps the window. Breaks are not their own cells.
    static func programs(on channel: Channel, lineup: Lineup, window: GuideWindow) -> [GuideProgram] {
        let gap = lineup.gapSeconds(for: channel)
        let windowStart = window.start.unixMilliseconds
        let windowEnd = window.end.unixMilliseconds
        let span = Double(window.zoom.milliseconds)
        guard span > 0 else { return [] }

        var cursor = windowStart
        var programs: [GuideProgram] = []
        var steps = 0
        while cursor < windowEnd && steps < 4_000 {
            steps += 1
            let slot = Schedule.airing(
                channel: channel,
                gapSeconds: gap,
                at: WallTime(unixMilliseconds: cursor)
            )
            switch slot {
            case .offAir(let off):
                let next = off.startsAt.unixMilliseconds
                cursor = next > cursor ? next : cursor + 1
            case .interstitial(let card):
                let next = card.entryEnd.unixMilliseconds
                cursor = next > cursor ? next : cursor + 1
            case .tape(let tape):
                var blockEnd = tape.entryEnd
                let following = Schedule.airing(channel: channel, gapSeconds: gap, at: tape.entryEnd)
                if case .interstitial(let card) = following {
                    blockEnd = card.entryEnd
                }
                let visibleStart = max(tape.entryStart.unixMilliseconds, windowStart)
                let visibleEnd = min(blockEnd.unixMilliseconds, windowEnd)
                if visibleEnd > visibleStart {
                    programs.append(GuideProgram(
                        id: "\(channel.id)-\(tape.versionEpoch.unixMilliseconds)-\(tape.cycle)-\(tape.itemIndex)",
                        channelID: channel.id,
                        title: tape.item.title,
                        startsAt: tape.entryStart,
                        endsAt: blockEnd,
                        fractionX: Double(visibleStart - windowStart) / span,
                        fractionWidth: Double(visibleEnd - visibleStart) / span
                    ))
                }
                let next = blockEnd.unixMilliseconds
                cursor = next > cursor ? next : cursor + 1
            }
        }
        return programs
    }
}
