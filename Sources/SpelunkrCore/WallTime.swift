import Foundation

/// An absolute UTC instant, stored as whole milliseconds since the Unix epoch.
///
/// Schedule math uses this integer so a tape boundary does not depend on binary
/// floating-point error. Time zones are a display concern and never enter the math.
public struct WallTime: Equatable, Sendable, Comparable {
    public let unixMilliseconds: Int64

    public init(unixMilliseconds: Int64) {
        self.unixMilliseconds = unixMilliseconds
    }

    public func adding(milliseconds: Int64) -> WallTime {
        WallTime(unixMilliseconds: unixMilliseconds + milliseconds)
    }

    public func adding(seconds: Int) -> WallTime {
        adding(milliseconds: Int64(seconds) * 1_000)
    }

    public static func < (lhs: WallTime, rhs: WallTime) -> Bool {
        lhs.unixMilliseconds < rhs.unixMilliseconds
    }

    /// Parses `YYYY-MM-DDTHH:MM:SSZ`, with an optional 1–3 digit fraction of a second.
    /// The value is UTC. Other offsets are rejected so a local time cannot sneak into the schedule.
    public init?(iso8601 string: String) {
        let chars = Array(string)
        guard chars.count >= 20 else { return nil }
        guard chars[4] == "-", chars[7] == "-", chars[10] == "T",
              chars[13] == ":", chars[16] == ":" else { return nil }
        guard let year = Self.digits(chars, 0, 4),
              let month = Self.digits(chars, 5, 2),
              let day = Self.digits(chars, 8, 2),
              let hour = Self.digits(chars, 11, 2),
              let minute = Self.digits(chars, 14, 2),
              let second = Self.digits(chars, 17, 2) else { return nil }

        var index = 19
        var millisecond = 0
        if index < chars.count, chars[index] == "." {
            index += 1
            let fractionStart = index
            while index < chars.count, chars[index].isNumber {
                index += 1
            }
            let fractionCount = index - fractionStart
            guard (1...3).contains(fractionCount),
                  let fraction = Self.digits(chars, fractionStart, fractionCount) else { return nil }
            var scale = 1
            for _ in 0..<(3 - fractionCount) {
                scale *= 10
            }
            millisecond = fraction * scale
        }
        guard index == chars.count - 1, chars[index] == "Z" else { return nil }
        self.init(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute,
            second: second,
            millisecond: millisecond
        )
    }

    init?(year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int, millisecond: Int) {
        guard (1...12).contains(month),
              (0...23).contains(hour),
              (0...59).contains(minute),
              (0...59).contains(second),
              (0...999).contains(millisecond) else { return nil }
        guard (1...Self.daysInMonth(year: year, month: month)).contains(day) else { return nil }
        let days = Self.daysFromCivil(year: year, month: month, day: day)
        unixMilliseconds = (days * 86_400 + Int64(hour) * 3_600 + Int64(minute) * 60 + Int64(second)) * 1_000
            + Int64(millisecond)
    }

    private static func digits(_ chars: [Character], _ start: Int, _ count: Int) -> Int? {
        guard start >= 0, start + count <= chars.count else { return nil }
        var value = 0
        for offset in 0..<count {
            guard let digit = chars[start + offset].wholeNumberValue else { return nil }
            value = value * 10 + digit
        }
        return value
    }

    private static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 1, 3, 5, 7, 8, 10, 12:
            return 31
        case 4, 6, 9, 11:
            return 30
        case 2:
            let leap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
            return leap ? 29 : 28
        default:
            return 0
        }
    }

    /// Days since 1970-01-01 in the proleptic Gregorian calendar.
    /// Howard Hinnant's `days_from_civil`, so leap years stay exact without `Date`.
    private static func daysFromCivil(year: Int, month: Int, day: Int) -> Int64 {
        var year = year
        if month <= 2 {
            year -= 1
        }
        let era = (year >= 0 ? year : year - 399) / 400
        let yearOfEra = year - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return Int64(era) * 146_097 + Int64(dayOfEra) - 719_468
    }
}
