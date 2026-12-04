import AVFoundation
import SwiftUI
import UIKit
import SpelunkrCore

struct PlayerScreen: View {
    @StateObject private var controller: PlayerController
    @StateObject private var bridge = PlayerBridgeHolder()
    @State private var showOverlay = true

    init(lineup: Lineup? = nil, now: @escaping () -> WallTime = SystemClock.now) {
        let resolved = lineup ?? ((try? Lineup.sample()) ?? Lineup(gapSeconds: 8, channels: []))
        _controller = StateObject(wrappedValue: PlayerController(lineup: resolved, now: now))
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            PlayerLayerView(player: bridge.bridge.player)
                .ignoresSafeArea()
            cover
            if showOverlay {
                ChannelOverlay(banner: controller.channel)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .focusable()
        .onMoveCommand { direction in
            switch direction {
            case .up:
                controller.channelUp()
            case .down:
                controller.channelDown()
            default:
                break
            }
        }
        .task {
            bridge.bridge.onReady = { controller.noteReady() }
            bridge.bridge.onFailed = { controller.noteFailure() }
            let skew = await ArchiveClock.measure()
            controller.applyClockSkew(skew)
            while !Task.isCancelled {
                controller.sync(playerMediaSeconds: bridge.bridge.currentMediaSeconds())
                bridge.bridge.apply(controller.playbackRequest)
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        .task(id: controller.channel.id) {
            showOverlay = true
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            showOverlay = false
        }
    }

    @ViewBuilder
    private var cover: some View {
        switch controller.phase {
        case .tuning(let request):
            TuningCardView(dialLabel: controller.channel.dialLabel, channelName: controller.channel.name, title: request.title)
        case .playing:
            EmptyView()
        case .bumper(let card):
            BumperCardView(dialLabel: controller.channel.dialLabel, channelName: controller.channel.name, card: card)
        case .failed(let card):
            FailureCardView(card: card)
        case .offAir(let card):
            OffAirCardView(card: card)
        }
    }

}

private struct ChannelOverlay: View {
    var banner: ChannelBanner

    var body: some View {
        HStack(spacing: 16) {
            Text(banner.dialLabel)
                .font(.system(size: 46, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 0.90, green: 0.70, blue: 0.36))
            Text(banner.name)
                .font(.system(size: 32, weight: .medium, design: .rounded))
                .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
        .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 16))
        .padding(48)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Channel \(banner.dialLabel), \(banner.name)")
    }
}

private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerHostView {
        let view = PlayerHostView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ view: PlayerHostView, context: Context) {
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
    }
}

private final class PlayerHostView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

/// StateObject needs an ObservableObject. The bridge is main-actor isolated because it owns AVPlayer.
@MainActor
private final class PlayerBridgeHolder: ObservableObject {
    let bridge = ArchivePlayerBridge()
}
