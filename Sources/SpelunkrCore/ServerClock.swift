import Foundation

/// How far the device clock should be moved after reading an HTTP `Date` header.
public struct ClockCorrection: Equatable, Sendable {
    /// Seconds to add to the device clock. Zero when the header is missing or close enough.
    public var skewSeconds: TimeInterval
    /// True only when the server date was far enough from local time to use.
    public var usedServerDate: Bool
}

/// Server-time correction.
///
/// Compare the HTTP `Date` header with the local clock at the midpoint of the request
/// (halfway between send and receive), so one-way network delay is not treated as clock error.
/// Use the server date only when it differs from that midpoint by more than 2 seconds.
/// A smaller difference is normal for a device whose clock is set by NTP, and is ignored.
public enum ServerClock {
    public static let correctionThreshold: TimeInterval = 2

    public static func midpoint(
        requestSentUnixSeconds: TimeInterval,
        responseReceivedUnixSeconds: TimeInterval
    ) -> TimeInterval {
        let roundTrip = responseReceivedUnixSeconds - requestSentUnixSeconds
        return requestSentUnixSeconds + roundTrip / 2
    }

    public static func correction(
        serverUnixSeconds: TimeInterval?,
        localMidpointUnixSeconds: TimeInterval
    ) -> ClockCorrection {
        guard let serverUnixSeconds else {
            return ClockCorrection(skewSeconds: 0, usedServerDate: false)
        }
        let delta = serverUnixSeconds - localMidpointUnixSeconds
        if abs(delta) > correctionThreshold {
            return ClockCorrection(skewSeconds: delta, usedServerDate: true)
        }
        return ClockCorrection(skewSeconds: 0, usedServerDate: false)
    }

    /// Apply a skew to a local Unix millisecond timestamp.
    /// The skew is rounded to the nearest millisecond, halves away from zero.
    public static func correctedUnixMilliseconds(
        localUnixMilliseconds: Int64,
        skewSeconds: TimeInterval
    ) -> Int64 {
        let skewMilliseconds = (skewSeconds * 1_000).rounded(.toNearestOrAwayFromZero)
        return localUnixMilliseconds + Int64(skewMilliseconds)
    }

    /// Parses an IMF-fixdate HTTP `Date` value, such as `Thu, 01 Jan 2026 00:00:00 GMT`.
    /// The weekday is not checked. `GMT` and `UTC` are both accepted.
    public static func parseHTTPDate(_ header: String) -> WallTime? {
        let parts = header.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard parts.count == 6 else { return nil }
        let monthNames = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        guard let monthIndex = monthNames.firstIndex(of: parts[2].lowercased()) else { return nil }
        let time = parts[4].split(separator: ":").map(String.init)
        guard time.count == 3,
              let day = Int(parts[1]),
              let year = Int(parts[3]),
              let hour = Int(time[0]),
              let minute = Int(time[1]),
              let second = Int(time[2]) else { return nil }
        let zone = parts[5].uppercased()
        guard zone == "GMT" || zone == "UTC" else { return nil }
        return WallTime(
            year: year,
            month: monthIndex + 1,
            day: day,
            hour: hour,
            minute: minute,
            second: second,
            millisecond: 0
        )
    }
}
