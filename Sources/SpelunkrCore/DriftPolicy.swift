import Foundation

/// Periodic playback correction.
///
/// On a tune the player seeks once, to the media time the schedule asks for.
/// After that, look again every `recheckInterval` seconds and seek only when the
/// player and the schedule disagree by more than `seekThreshold` seconds.
/// A smaller disagreement is left alone so the player is not constantly rebuffering.
public struct DriftPolicy: Equatable, Sendable {
    public static let standardRecheckInterval: TimeInterval = 10
    public static let standardSeekThreshold: TimeInterval = 8

    public static let standard = DriftPolicy(
        recheckInterval: standardRecheckInterval,
        seekThreshold: standardSeekThreshold
    )

    public let recheckInterval: TimeInterval
    public let seekThreshold: TimeInterval

    public init(recheckInterval: TimeInterval, seekThreshold: TimeInterval) {
        self.recheckInterval = recheckInterval
        self.seekThreshold = seekThreshold
    }

    public func shouldRecheck(secondsSinceLastCheck: TimeInterval) -> Bool {
        secondsSinceLastCheck >= recheckInterval
    }

    public enum Action: Equatable, Sendable {
        /// Keep playing. The disagreement is within the threshold, or it is not time to look.
        case hold
        /// Seek the player to this media time, in seconds from the start of the file.
        case reseek(TimeInterval)
    }

    /// Decide from the player's current media time and the media time the schedule wants.
    /// Re-seek only when the absolute difference is strictly greater than `seekThreshold`.
    public func action(playerMediaSeconds: TimeInterval, wantedMediaSeconds: TimeInterval) -> Action {
        let drift = playerMediaSeconds - wantedMediaSeconds
        if abs(drift) > seekThreshold {
            return .reseek(wantedMediaSeconds)
        }
        return .hold
    }

    public struct Decision: Equatable, Sendable {
        public var checked: Bool
        public var action: Action
    }

    /// The watchdog: no decision is made until `recheckInterval` has elapsed,
    /// and even then a drift of `seekThreshold` seconds or less does not seek.
    public func check(
        playerMediaSeconds: TimeInterval,
        wantedMediaSeconds: TimeInterval,
        secondsSinceLastCheck: TimeInterval
    ) -> Decision {
        guard shouldRecheck(secondsSinceLastCheck: secondsSinceLastCheck) else {
            return Decision(checked: false, action: .hold)
        }
        return Decision(
            checked: true,
            action: action(playerMediaSeconds: playerMediaSeconds, wantedMediaSeconds: wantedMediaSeconds)
        )
    }
}
