import Foundation
import SpelunkrCore

/// Reads the Date header on an archive.org response and turns it into a clock skew.
enum ArchiveClock {
    static func skew(from response: HTTPURLResponse, sent: Date, received: Date) -> TimeInterval {
        guard let header = response.value(forHTTPHeaderField: "Date"),
              let server = ServerClock.parseHTTPDate(header) else {
            return 0
        }
        let midpoint = ServerClock.midpoint(
            requestSentUnixSeconds: sent.timeIntervalSince1970,
            responseReceivedUnixSeconds: received.timeIntervalSince1970
        )
        let serverSeconds = TimeInterval(server.unixMilliseconds) / 1_000
        return ServerClock.correction(
            serverUnixSeconds: serverSeconds,
            localMidpointUnixSeconds: midpoint
        ).skewSeconds
    }

    /// A small ranged request. URLSession follows the redirect; the Date header is the one we keep.
    static func measure(session: URLSession = .shared) async -> TimeInterval {
        guard let url = URL(string: "https://archive.org/") else { return 0 }
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 15
        let sent = Date()
        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return 0 }
            return skew(from: http, sent: sent, received: Date())
        } catch {
            return 0
        }
    }
}
