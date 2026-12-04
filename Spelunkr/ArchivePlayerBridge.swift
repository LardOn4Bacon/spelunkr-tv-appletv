import AVFoundation
import Foundation

/// Plays one archive.org URL in AVPlayer and reports ready or failed.
/// AVPlayer follows the 302 from archive.org to the data node.
@MainActor
final class ArchivePlayerBridge {
    let player = AVPlayer()
    var onReady: () -> Void = {}
    var onFailed: () -> Void = {}

    private var active: PlaybackRequest?
    private var loadedGeneration = -1
    private var appliedSeekGeneration = -1
    private var ready = false
    private var reportedFailure = false
    private var statusObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var timeoutTask: Task<Void, Never>?

    init() {
        player.automaticallyWaitsToMinimizeStalling = false
    }

    func currentMediaSeconds() -> TimeInterval? {
        guard ready else { return nil }
        let seconds = player.currentTime().seconds
        guard seconds.isFinite else { return nil }
        return seconds
    }

    func apply(_ request: PlaybackRequest?) {
        guard let request else {
            stop()
            return
        }
        active = request
        if request.loadGeneration != loadedGeneration {
            loadedGeneration = request.loadGeneration
            appliedSeekGeneration = -1
            ready = false
            reportedFailure = false
            install(AVPlayerItem(url: request.url), generation: request.loadGeneration)
            return
        }
        if ready, request.seekGeneration != appliedSeekGeneration {
            appliedSeekGeneration = request.seekGeneration
            seek(to: request.seekSeconds, generation: loadedGeneration)
        }
    }

    private func install(_ item: AVPlayerItem, generation: Int) {
        timeoutTask?.cancel()
        statusObservation = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        player.replaceCurrentItem(with: item)
        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            let status = item.status
            Task { @MainActor in
                self?.handle(status: status, generation: generation)
            }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.fail(generation: generation, ignoreIfReady: false)
            }
        }
        timeoutTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 60_000_000_000)
            guard !Task.isCancelled else { return }
            self.fail(generation: generation, ignoreIfReady: true)
        }
    }

    private func handle(status: AVPlayerItem.Status, generation: Int) {
        guard loadedGeneration == generation else { return }
        switch status {
        case .readyToPlay:
            guard !ready else { return }
            ready = true
            timeoutTask?.cancel()
            let seconds = active?.seekSeconds ?? 0
            appliedSeekGeneration = active?.seekGeneration ?? appliedSeekGeneration
            seek(to: seconds, generation: generation)
            onReady()
        case .failed:
            fail(generation: generation, ignoreIfReady: false)
        case .unknown:
            break
        @unknown default:
            break
        }
    }

    private func seek(to seconds: TimeInterval, generation: Int) {
        let time = CMTime(seconds: max(0, seconds), preferredTimescale: 600)
        player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            Task { @MainActor in
                guard let self, finished, self.loadedGeneration == generation else { return }
                self.player.play()
            }
        }
    }

    private func fail(generation: Int, ignoreIfReady: Bool) {
        if ignoreIfReady, ready { return }
        guard loadedGeneration == generation, !reportedFailure else { return }
        reportedFailure = true
        timeoutTask?.cancel()
        player.pause()
        onFailed()
    }

    private func stop() {
        timeoutTask?.cancel()
        statusObservation = nil
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
            self.endObserver = nil
        }
        player.pause()
        if player.currentItem != nil {
            player.replaceCurrentItem(with: nil)
        }
        loadedGeneration = -1
        ready = false
        active = nil
    }
}
