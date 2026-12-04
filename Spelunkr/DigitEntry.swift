import Foundation
import SpelunkrCore

/// Three-digit channel entry. Commits at the third digit, on confirm, or after 1.5 seconds of silence.
struct DigitEntry: Equatable {
    static let idleMilliseconds: Int64 = 1_500
    static let maxDigits = 3

    private(set) var digits: String = ""
    private var lastInputMs: Int64?

    enum Result: Equatable {
        case typing(String)
        case commit(Int)
    }

    mutating func type(_ digit: Int, at now: WallTime) -> Result {
        guard (0...9).contains(digit) else { return .typing(digits) }
        if digits.count >= Self.maxDigits {
            digits = ""
        }
        digits.append(Character(String(digit)))
        lastInputMs = now.unixMilliseconds
        if digits.count == Self.maxDigits {
            return commit()
        }
        return .typing(digits)
    }

    mutating func backspace(at now: WallTime) -> Result {
        guard !digits.isEmpty else { return .typing(digits) }
        digits.removeLast()
        lastInputMs = digits.isEmpty ? nil : now.unixMilliseconds
        return .typing(digits)
    }

    mutating func confirm() -> Result? {
        guard !digits.isEmpty else { return nil }
        return commit()
    }

    /// Commit when the last digit is at least 1.5 seconds old. A shorter wait leaves the buffer alone.
    mutating func tick(at now: WallTime) -> Result? {
        guard !digits.isEmpty, let lastInputMs else { return nil }
        guard now.unixMilliseconds - lastInputMs >= Self.idleMilliseconds else { return nil }
        return commit()
    }

    /// Dial numbers are the integer value of the digits, so 02 and 2 are the same channel.
    static func channelID(for dial: Int, in lineup: Lineup) -> String? {
        lineup.channelsInDialOrder.first { $0.dial == dial }?.id
    }

    private mutating func commit() -> Result {
        let value = Int(digits) ?? 0
        digits = ""
        lastInputMs = nil
        return .commit(value)
    }
}

/// Two Play/Pause presses inside the window jump to the last channel. A single press does not.
struct PlayPauseGesture: Equatable {
    static let doublePressWindow: TimeInterval = 0.4

    private var lastPress: Date?

    mutating func press(at date: Date) -> Bool {
        if let lastPress, date.timeIntervalSince(lastPress) <= Self.doublePressWindow {
            self.lastPress = nil
            return true
        }
        lastPress = date
        return false
    }
}
