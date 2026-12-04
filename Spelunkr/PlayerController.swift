import Combine
import Foundation
import SpelunkrCore

/// What the screen should show, and what the player should load.
enum PlayerPhase: Equatable {
    case tuning(PlaybackRequest)
    case playing(PlaybackRequest)
    case bumper(BumperCard)
    case failed(FailureCard)
    case offAir(OffAirCard)
}

struct PlaybackRequest: Equatable {
    var url: URL
    /// Bumps when the file to load changes.
    var loadGeneration: Int
    /// Bumps when the player should seek, including the first seek and a drift correction.
    var seekGeneration: Int
    var seekSeconds: TimeInterval
    var title: String
    var channelID: String
    var itemIndex: Int
    var cycle: Int64
    var versionEpochMs: Int64
    /// How many failed loads of this tape have already been counted. Zero is the first try.
    var attempt: Int = 0

    func identifies(_ slot: TapeSlot) -> Bool {
        channelID == slot.channelID
            && itemIndex == slot.itemIndex
            && cycle == slot.cycle
            && versionEpochMs == slot.versionEpoch.unixMilliseconds
    }
}

struct BumperCard: Equatable {
    var nextTitle: String
    var remainingSeconds: TimeInterval
    var upNext: Bool
}

struct FailureCard: Equatable {
    var tapeTitle: String
    var nextTitle: String
}

struct OffAirCard: Equatable {
    var firstTitle: String
    var startsAt: WallTime
}

struct ChannelBanner: Equatable {
    var id: String
    var dial: Int
    var name: String
    var dialLabel: String
}

/// The line under the channel name: what is on, and how long it has left.
struct OnAirLine: Equatable {
    var title: String
    var timeLeft: String
}

/// Decides which tape to load, where to seek, and when a break card is on screen.
///
/// The schedule comes from SpelunkrCore. This type does not touch AVPlayer, so tests can
/// drive it with a fixed clock.
@MainActor
final class PlayerController: ObservableObject {
    @Published private(set) var phase: PlayerPhase
    @Published private(set) var channel: ChannelBanner
    @Published private(set) var onAir = OnAirLine(title: "", timeLeft: "")
    @Published private(set) var lastChannelID: String?

    private let lineup: Lineup
    private let channels: [Channel]
    private let now: () -> WallTime
    private let drift = DriftPolicy.standard
    private var index: Int
    private var skewSeconds: TimeInterval = 0
    private var loadGeneration = 0
    private var seekGeneration = 0
    private var lastDriftCheck: WallTime?
    private var forceDriftCheck = false
    private var failedTape: TapeKey?
    private var attemptKey: TapeKey?
    private var loadAttempts = 0
    private var retryAfter: WallTime?
    private let remember: ((String) -> Void)?

    static let retryLimit = 3
    static let retryGapMilliseconds: Int64 = 2_000

    private struct TapeKey: Equatable {
        var channelID: String
        var versionEpochMs: Int64
        var cycle: Int64
        var itemIndex: Int

        init(_ slot: TapeSlot) {
            channelID = slot.channelID
            versionEpochMs = slot.versionEpoch.unixMilliseconds
            cycle = slot.cycle
            itemIndex = slot.itemIndex
        }

        init(_ request: PlaybackRequest) {
            channelID = request.channelID
            versionEpochMs = request.versionEpochMs
            cycle = request.cycle
            itemIndex = request.itemIndex
        }
    }

    init(
        lineup: Lineup,
        now: @escaping () -> WallTime,
        startingChannelID: String? = nil,
        remember: ((String) -> Void)? = nil
    ) {
        self.lineup = lineup
        self.channels = lineup.channelsInDialOrder
        self.now = now
        self.remember = remember
        lastChannelID = nil
        if channels.isEmpty {
            index = 0
            channel = ChannelBanner(id: "none", dial: 0, name: "No channels", dialLabel: "--")
            phase = .failed(FailureCard(tapeTitle: "No channels", nextTitle: ""))
            return
        }
        if let startingChannelID, let found = channels.firstIndex(where: { $0.id == startingChannelID }) {
            index = found
        } else {
            index = 0
        }
        channel = Self.banner(for: channels[index])
        phase = .offAir(OffAirCard(firstTitle: "", startsAt: WallTime(unixMilliseconds: 0)))
        remember?(channels[index].id)
        sync(playerMediaSeconds: nil)
    }

    var playbackRequest: PlaybackRequest? {
        switch phase {
        case .tuning(let request), .playing(let request):
            return request
        case .bumper, .failed, .offAir:
            return nil
        }
    }

    func channelUp() {
        step(1)
    }

    func channelDown() {
        step(-1)
    }

    var scheduleLineup: Lineup { lineup }

    func currentTime() -> WallTime {
        correctedNow()
    }

    /// Tune a dial number. An unknown number leaves the current channel alone.
    @discardableResult
    func tune(dial: Int) -> Bool {
        guard let match = channels.firstIndex(where: { $0.dial == dial }) else { return false }
        select(index: match)
        return true
    }

    /// Tune a channel and show it live, from the guide or a direct jump.
    @discardableResult
    func tune(channelID: String) -> Bool {
        guard let match = channels.firstIndex(where: { $0.id == channelID }) else { return false }
        select(index: match)
        return true
    }

    /// Swap back to the channel that was on before the last change.
    @discardableResult
    func jumpToLastChannel() -> Bool {
        guard let lastChannelID, let match = channels.firstIndex(where: { $0.id == lastChannelID }) else {
            return false
        }
        select(index: match)
        return true
    }

    /// The current file could not be played. Try the same tape again, up to three loads,
    /// then stay on the error card until the schedule moves to the next entry.
    func noteFailure() {
        let request: PlaybackRequest
        switch phase {
        case .tuning(let current), .playing(let current):
            request = current
        case .bumper, .failed, .offAir:
            return
        }
        let key = TapeKey(request)
        if attemptKey != key {
            attemptKey = key
            loadAttempts = 0
        }
        loadAttempts += 1
        if loadAttempts >= Self.retryLimit {
            failedTape = key
            retryAfter = nil
            sync(playerMediaSeconds: nil)
            return
        }
        retryAfter = correctedNow().adding(milliseconds: Self.retryGapMilliseconds)
        var waiting = request
        waiting.attempt = loadAttempts
        phase = .tuning(waiting)
    }

    func noteReady() {
        guard case .tuning(let request) = phase else { return }
        phase = .playing(request)
        lastDriftCheck = correctedNow()
    }

    /// Apply a clock correction from an HTTP Date header. The next sync seeks if the
    /// player is now more than the drift threshold away from the schedule.
    func applyClockSkew(_ seconds: TimeInterval) {
        skewSeconds = seconds
        forceDriftCheck = true
        sync(playerMediaSeconds: nil)
    }

    func sync(playerMediaSeconds: TimeInterval?) {
        guard !channels.isEmpty else { return }
        let channel = channels[index]
        let moment = correctedNow()
        guard let slot = Schedule.airing(lineup: lineup, channelID: channel.id, at: moment) else { return }
        switch slot {
        case .offAir(let off):
            failedTape = nil
            setOnAir(title: off.firstItem.title, remainingMilliseconds: nil)
            phase = .offAir(OffAirCard(firstTitle: off.firstItem.title, startsAt: off.startsAt))
        case .interstitial(let card):
            setOnAir(title: card.nextItem.title, remainingMilliseconds: card.remainingMilliseconds)
            phase = .bumper(BumperCard(
                nextTitle: card.nextItem.title,
                remainingSeconds: TimeInterval(card.remainingMilliseconds) / 1_000,
                upNext: card.kind == .upNext
            ))
        case .tape(let tape):
            setOnAir(title: tape.item.title, remainingMilliseconds: tape.remainingMilliseconds)
            let key = TapeKey(tape)
            if failedTape == key {
                phase = .failed(FailureCard(
                    tapeTitle: tape.item.title,
                    nextTitle: upcomingTitle(after: tape, on: channel)
                ))
                return
            }
            if attemptKey != key {
                attemptKey = key
                loadAttempts = 0
                retryAfter = nil
            }
            var forceReload = false
            if let retryAfter {
                if moment.unixMilliseconds < retryAfter.unixMilliseconds {
                    return
                }
                self.retryAfter = nil
                forceReload = true
            }
            failedTape = nil
            follow(tape, at: moment, playerMediaSeconds: playerMediaSeconds, forceReload: forceReload)
        }
    }

    private func step(_ delta: Int) {
        guard !channels.isEmpty else { return }
        let count = channels.count
        let next = (index + delta % count + count) % count
        select(index: next)
    }

    private func select(index newIndex: Int) {
        guard channels.indices.contains(newIndex), newIndex != index else { return }
        lastChannelID = channels[index].id
        index = newIndex
        failedTape = nil
        lastDriftCheck = nil
        forceDriftCheck = false
        channel = Self.banner(for: channels[index])
        remember?(channels[index].id)
        sync(playerMediaSeconds: nil)
    }

    private func follow(
        _ tape: TapeSlot,
        at moment: WallTime,
        playerMediaSeconds: TimeInterval?,
        forceReload: Bool = false
    ) {
        let seek = tape.mediaTimeSeconds
        if !forceReload, var request = playbackRequest, request.identifies(tape) {
            if case .tuning = phase {
                request.seekSeconds = seek
                phase = .tuning(request)
                return
            }
            let due = forceDriftCheck || driftIsDue(at: moment)
            guard due, let playerMediaSeconds else { return }
            lastDriftCheck = moment
            forceDriftCheck = false
            switch drift.action(playerMediaSeconds: playerMediaSeconds, wantedMediaSeconds: seek) {
            case .hold:
                break
            case .reseek(let target):
                seekGeneration += 1
                request.seekGeneration = seekGeneration
                request.seekSeconds = target
                phase = .playing(request)
            }
            return
        }

        loadGeneration += 1
        seekGeneration += 1
        lastDriftCheck = nil
        forceDriftCheck = false
        phase = .tuning(PlaybackRequest(
            url: tape.item.downloadURL,
            loadGeneration: loadGeneration,
            seekGeneration: seekGeneration,
            seekSeconds: seek,
            title: tape.item.title,
            channelID: tape.channelID,
            itemIndex: tape.itemIndex,
            cycle: tape.cycle,
            versionEpochMs: tape.versionEpoch.unixMilliseconds,
            attempt: loadAttempts
        ))
    }

    private func driftIsDue(at moment: WallTime) -> Bool {
        guard let lastDriftCheck else { return true }
        let elapsed = TimeInterval(moment.unixMilliseconds - lastDriftCheck.unixMilliseconds) / 1_000
        return drift.shouldRecheck(secondsSinceLastCheck: elapsed)
    }

    private func upcomingTitle(after tape: TapeSlot, on channel: Channel) -> String {
        let next = Schedule.airing(
            channel: channel,
            gapSeconds: lineup.gapSeconds(for: channel),
            at: tape.entryEnd
        )
        switch next {
        case .tape(let slot):
            return slot.item.title
        case .interstitial(let card):
            return card.nextItem.title
        case .offAir(let off):
            return off.firstItem.title
        }
    }

    private func correctedNow() -> WallTime {
        let local = now().unixMilliseconds
        let corrected = ServerClock.correctedUnixMilliseconds(
            localUnixMilliseconds: local,
            skewSeconds: skewSeconds
        )
        return WallTime(unixMilliseconds: corrected)
    }

    private func setOnAir(title: String, remainingMilliseconds: Int64?) {
        let timeLeft: String
        if let remainingMilliseconds {
            let seconds = max(0, Int(remainingMilliseconds / 1_000))
            timeLeft = String(format: "%d:%02d left", seconds / 60, seconds % 60)
        } else {
            timeLeft = ""
        }
        let next = OnAirLine(title: title, timeLeft: timeLeft)
        if next != onAir {
            onAir = next
        }
    }

    private static func banner(for channel: Channel) -> ChannelBanner {
        ChannelBanner(
            id: channel.id,
            dial: channel.dial,
            name: channel.name,
            dialLabel: channel.dial < 100 ? String(format: "%02d", channel.dial) : String(channel.dial)
        )
    }
}

enum SystemClock {
    static func now() -> WallTime {
        let milliseconds = (Date().timeIntervalSince1970 * 1_000).rounded(.toNearestOrAwayFromZero)
        return WallTime(unixMilliseconds: Int64(milliseconds))
    }
}
