import AVFoundation
import XCTest
import Spelunkr

/// Loads a real faststart h.264 file through AVPlayer on the tvOS simulator.
/// archive.org answers with a 302; AVPlayer follows it.
@MainActor
final class ArchivePlaybackTests: XCTestCase {
    func testArchiveMP4BecomesReadyAndSeeksNearTheTarget() async throws {
        var problem: String?
        for _ in 0..<2 {
            problem = await playBarnDance()
            if problem == nil { return }
        }
        let message = problem ?? "The archive.org tape did not become ready"
        if message.localizedCaseInsensitiveContains("TLS")
            || message.localizedCaseInsensitiveContains("network")
            || message.localizedCaseInsensitiveContains("connection")
            || message.localizedCaseInsensitiveContains("timed out") {
            throw XCTSkip("archive.org was unreachable: \(message)")
        }
        XCTFail(message)
    }

    private func playBarnDance() async -> String? {
        let url = ArchiveMedia.downloadURL(archiveID: "the-barn-dance", file: "The Barn Dance.mp4")
        let item = AVPlayerItem(url: url)
        let player = AVPlayer(playerItem: item)
        let deadline = Date().addingTimeInterval(90)
        while item.status == .unknown, Date() < deadline {
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        guard item.status == .readyToPlay else {
            return item.error?.localizedDescription ?? "status \(item.status.rawValue)"
        }
        let target = 12.0
        let finished: Bool = await withCheckedContinuation { continuation in
            player.seek(
                to: CMTime(seconds: target, preferredTimescale: 600),
                toleranceBefore: .zero,
                toleranceAfter: .zero
            ) { done in
                continuation.resume(returning: done)
            }
        }
        let actual = player.currentTime().seconds
        player.pause()
        guard finished, actual.isFinite, abs(actual - target) <= 2 else {
            return "seek landed at \(actual), wanted \(target) (finished \(finished))"
        }
        return nil
    }
}
