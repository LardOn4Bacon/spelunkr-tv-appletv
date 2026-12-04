import AVFoundation
import SwiftUI
import UIKit
import SpelunkrCore

private enum PlayerFocus: Hashable {
    case surf
    case last
    case numbers
    case picture
}

struct PlayerScreen: View {
    @StateObject private var controller: PlayerController
    @StateObject private var bridge = PlayerBridgeHolder()
    @FocusState private var playerFocus: PlayerFocus?
    @State private var showOverlay = true
    @State private var showGuide = false
    @State private var showPad = false
    @State private var digits = DigitEntry()
    @State private var noChannelHint: String?
    @State private var hintUntil: Date?
    @State private var playPause = PlayPauseGesture()
    @State private var pictureMode = PictureMode.load()
    @State private var bannerHideToken = 0
    @StateObject private var surface = PlayerSurface()

    init(lineup: Lineup? = nil, now: @escaping () -> WallTime = SystemClock.now, startingChannelID: String? = nil) {
        let resolved = lineup ?? ((try? Lineup.sample()) ?? Lineup(gapSeconds: 8, channels: []))
        if ProcessInfo.processInfo.arguments.contains("-ui-interaction") {
            UserDefaults.standard.removeObject(forKey: Self.tunedChannelKey)
        }
        let stored = startingChannelID ?? UserDefaults.standard.string(forKey: Self.tunedChannelKey)
        _controller = StateObject(wrappedValue: PlayerController(
            lineup: resolved,
            now: now,
            startingChannelID: stored,
            remember: { UserDefaults.standard.set($0, forKey: Self.tunedChannelKey) }
        ))
    }

    private static let tunedChannelKey = "spelunkr.tunedChannelID"

    private var bannerIsFocused: Bool {
        switch playerFocus {
        case .last, .numbers, .picture: return true
        case .surf, nil: return false
        }
    }

    @Namespace private var screenFocus

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()
            if showGuide {
                GuideScreen(
                    lineup: controller.scheduleLineup,
                    now: { controller.currentTime() },
                    tunedChannelID: controller.channel.id,
                    player: bridge.bridge.player,
                    canvas: surface.canvas,
                    onTune: tuneFromGuide
                )
            }
            // One layer, owned here for the life of the screen. In the guide it is
            // moved into the preview's own bounds. It is the focused view, so there
            // is no button drawn on top of the picture.
            PlayerCanvasRepresentable(
                canvas: surface.canvas,
                player: bridge.bridge.player,
                gravity: pictureMode.videoGravity,
                guideVisible: showGuide,
                onSelect: selectOnPicture,
                onLongSelect: openPad,
                onUp: { controller.channelUp() },
                onDown: { controller.channelDown() },
                onLeft: focusNumbers
            )
            .ignoresSafeArea()
            .allowsHitTesting(!showGuide)
            .focused($playerFocus, equals: .surf)
            .focusEffectDisabled()
            .prefersDefaultFocus(!showGuide, in: screenFocus)
            .zIndex(showGuide ? 2 : 0)
            if !showGuide {
                cover
                    .allowsHitTesting(false)
            }
            if showPad && !showGuide {
                VStack {
                    Spacer()
                    HStack {
                        NumberPad(
                            digits: digits.digits,
                            hint: noChannelHint,
                            onDigit: type,
                            onBackspace: backspace,
                            onConfirm: confirmDigits
                        )
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 80)
                    .padding(.bottom, 64)
                }
            }
            if showOverlay && !showGuide {
                VStack {
                    Spacer()
                    HStack {
                        ChannelOverlay(
                            banner: controller.channel,
                            onAir: controller.onAir,
                            pictureLabel: pictureMode.label,
                            focus: $playerFocus,
                            onLast: jumpToLast,
                            onNumbers: openPad,
                            onPicture: cyclePicture
                        )
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 80)
                    .padding(.trailing, 80)
                    .padding(.bottom, 64)
                }
                .disabled(showPad)
                .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .background(Color.black.ignoresSafeArea())
        .focusScope(screenFocus)
        .defaultFocus($playerFocus, .surf)
        .onExitCommand {
            if showPad {
                showPad = false
                playerFocus = .surf
            } else if bannerIsFocused {
                playerFocus = .surf
            } else if showGuide {
                showGuide = false
                playerFocus = .surf
            } else {
                showGuide = true
                showPad = false
            }
        }
        .onPlayPauseCommand {
            if playPause.press(at: Date()) {
                jumpToLast()
            }
        }
        .onKeyPress(characters: .decimalDigits) { press in
            guard let digit = press.characters.first?.wholeNumberValue else { return .ignored }
            showPad = true
            type(digit)
            return .handled
        }
        .onAppear {
            playerFocus = .surf
            bannerHideToken += 1
        }
        .onChange(of: playerFocus) { _, focus in
            if focus == .last || focus == .numbers || focus == .picture {
                showOverlay = true
            } else {
                bannerHideToken += 1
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
                var entry = digits
                // UI tests pause on each remote press while they read focus.
                // That pause is longer than the 1.5 second idle commit, so a
                // partial number would tune before the rest of the digits.
                let uiInteraction = ProcessInfo.processInfo.arguments.contains("-ui-interaction")
                if !uiInteraction, let committed = entry.tick(at: controller.currentTime()) {
                    digits = entry
                    apply(committed)
                }
                if let hintUntil, Date() >= hintUntil {
                    noChannelHint = nil
                    self.hintUntil = nil
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        .task(id: controller.channel.id) {
            showOverlay = true
            if !bannerIsFocused {
                bannerHideToken += 1
            }
        }
        .task(id: bannerHideToken) {
            guard !bannerIsFocused else { return }
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !bannerIsFocused && !showPad && !showGuide {
                showOverlay = false
            }
        }
    }

    private func type(_ digit: Int) {
        var entry = digits
        let result = entry.type(digit, at: controller.currentTime())
        digits = entry
        apply(result)
    }

    private func backspace() {
        var entry = digits
        _ = entry.backspace(at: controller.currentTime())
        digits = entry
        noChannelHint = nil
    }

    private func confirmDigits() {
        var entry = digits
        guard let result = entry.confirm() else { return }
        digits = entry
        apply(result)
    }

    private func apply(_ result: DigitEntry.Result) {
        guard case .commit(let dial) = result else { return }
        if controller.tune(dial: dial) {
            noChannelHint = nil
            showPad = false
            showGuide = false
        } else {
            noChannelHint = "No channel"
            hintUntil = Date().addingTimeInterval(1.5)
        }
    }

    private func openPad() {
        showPad = true
        showGuide = false
        showOverlay = true
    }

    /// Select on the picture, with no banner button focused, opens the pad.
    private func selectOnPicture() {
        openPad()
    }

    private func focusNumbers() {
        showOverlay = true
        playerFocus = .numbers
    }

    private func cyclePicture() {
        pictureMode = pictureMode.next
        pictureMode.save()
        showOverlay = true
    }

    private func tuneFromGuide(_ channelID: String) {
        controller.tune(channelID: channelID)
        showGuide = false
    }

    private func jumpToLast() {
        if controller.jumpToLastChannel() {
            showPad = false
            showGuide = false
        }
    }

    @ViewBuilder
    private var cover: some View {
        switch controller.phase {
        case .tuning(let request):
            TuningCardView(
                dialLabel: controller.channel.dialLabel,
                channelName: controller.channel.name,
                title: request.title,
                attempt: request.attempt
            )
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
    var onAir: OnAirLine
    var pictureLabel: String
    var focus: FocusState<PlayerFocus?>.Binding
    var onLast: () -> Void
    var onNumbers: () -> Void
    var onPicture: () -> Void

    var body: some View {
        HStack(spacing: 18) {
            Text(banner.dialLabel)
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 0.90, green: 0.70, blue: 0.36))
                .accessibilityIdentifier("channel-dial")
            Text(banner.name)
                .font(.system(size: 28, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
                .lineLimit(1)
                .accessibilityIdentifier("channel-name")
            Text(onAir.title)
                .font(.system(size: 22, weight: .medium, design: .rounded))
                .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90).opacity(0.86))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 280, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("banner-title")
            if !onAir.timeLeft.isEmpty {
                Text(onAir.timeLeft)
                    .font(.system(size: 20, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(red: 0.90, green: 0.70, blue: 0.36))
                    .lineLimit(1)
                    .accessibilityIdentifier("banner-time-left")
            }
            Button("Numbers", action: onNumbers)
                .buttonStyle(OverlayButtonStyle())
                .focused(focus, equals: .numbers)
                .accessibilityIdentifier("numbers-button")
            Button("Last", action: onLast)
                .buttonStyle(OverlayButtonStyle())
                .focused(focus, equals: .last)
                .accessibilityIdentifier("last-button")
            Button(pictureLabel, action: onPicture)
                .buttonStyle(OverlayButtonStyle())
                .focused(focus, equals: .picture)
                .accessibilityIdentifier("picture-button")
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
        .fixedSize(horizontal: true, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color.black.opacity(0.72))
                .accessibilityIdentifier("channel-banner")
        )
        .focusSection()
        .onMoveCommand { direction in
            switch direction {
            case .up, .down:
                focus.wrappedValue = .surf
            default:
                break
            }
        }
    }
}

private struct OverlayButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        OverlayButtonBody(configuration: configuration)
    }
}

private struct OverlayButtonBody: View {
    @Environment(\.isFocused) private var focused
    var configuration: ButtonStyleConfiguration

    var body: some View {
        configuration.label
            .font(.system(size: 20, weight: .semibold, design: .rounded))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(focused ? Color(red: 0.90, green: 0.70, blue: 0.36) : Color.white.opacity(0.12), in: Capsule())
            .foregroundStyle(focused ? Color.black : Color.white)
    }
}

/// Owns the single player view. The guide moves that view; it does not make another layer.
@MainActor
final class PlayerSurface: ObservableObject {
    let canvas = PlayerCanvas()
}

struct PlayerCanvasRepresentable: UIViewRepresentable {
    var canvas: PlayerCanvas
    var player: AVPlayer
    var gravity: AVLayerVideoGravity
    var guideVisible: Bool
    var onSelect: () -> Void
    var onLongSelect: () -> Void
    var onUp: () -> Void
    var onDown: () -> Void
    var onLeft: () -> Void

    func makeUIView(context: Context) -> PlayerCanvas { canvas }

    func updateUIView(_ canvas: PlayerCanvas, context: Context) {
        canvas.attach(player, gravity: gravity)
        canvas.bind(
            acceptsFocus: !guideVisible,
            onSelect: onSelect,
            onLongSelect: onLongSelect,
            onUp: onUp,
            onDown: onDown,
            onLeft: onLeft
        )
        canvas.isUserInteractionEnabled = !guideVisible
        if !guideVisible {
            canvas.previewFrame = nil
            canvas.setNeedsLayout()
        }
    }
}

/// Full-screen host. The player view is a subview that is either the whole screen
/// or exactly the guide preview's bounds. Nothing is drawn on top of that view.
final class PlayerCanvas: UIView {
    let host = PlayerHostView()
    var previewFrame: CGRect? {
        didSet { setNeedsLayout() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isOpaque = true
        isAccessibilityElement = false
        host.isUserInteractionEnabled = true
        addSubview(host)
    }

    required init?(coder: NSCoder) { nil }

    override var canBecomeFocused: Bool { host.acceptsFocus }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let mine = presses.filter { Self.handled($0) }
        let rest = presses.subtracting(mine)
        if !mine.isEmpty { host.pressesBegan(mine, with: event) }
        if !rest.isEmpty { super.pressesBegan(rest, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let mine = presses.filter { Self.handled($0) }
        let rest = presses.subtracting(mine)
        if !mine.isEmpty { host.pressesEnded(mine, with: event) }
        if !rest.isEmpty { super.pressesEnded(rest, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let mine = presses.filter { Self.handled($0) }
        let rest = presses.subtracting(mine)
        if !mine.isEmpty { host.pressesCancelled(mine, with: event) }
        if !rest.isEmpty { super.pressesCancelled(rest, with: event) }
    }

    private static func handled(_ press: UIPress) -> Bool {
        switch press.type {
        case .select, .upArrow, .downArrow, .leftArrow:
            return true
        default:
            return false
        }
    }

    func attach(_ player: AVPlayer, gravity: AVLayerVideoGravity) {
        host.attach(player, gravity: gravity)
    }

    func bind(
        acceptsFocus: Bool,
        onSelect: @escaping () -> Void,
        onLongSelect: @escaping () -> Void,
        onUp: @escaping () -> Void,
        onDown: @escaping () -> Void,
        onLeft: @escaping () -> Void
    ) {
        host.acceptsFocus = acceptsFocus
        host.onSelect = onSelect
        host.onLongSelect = onLongSelect
        host.onUp = onUp
        host.onDown = onDown
        host.onLeft = onLeft
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if let previewFrame, previewFrame.width > 1, previewFrame.height > 1 {
            host.frame = previewFrame
            host.clipsToBounds = true
            host.layer.cornerRadius = 14
            backgroundColor = .clear
            isOpaque = false
            isAccessibilityElement = false
            accessibilityIdentifier = nil
            host.isAccessibilityElement = true
            host.accessibilityIdentifier = "full-screen-player"
        } else {
            host.frame = bounds
            host.clipsToBounds = false
            host.layer.cornerRadius = 0
            backgroundColor = .black
            isOpaque = true
            // The canvas is what has focus. It is the only element with this id.
            host.isAccessibilityElement = false
            host.accessibilityIdentifier = nil
            isAccessibilityElement = true
            accessibilityIdentifier = "full-screen-player"
            accessibilityLabel = "Full screen player"
            accessibilityValue = host.accessibilityValue
        }
    }

}

final class PlayerHostView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    var acceptsFocus = true
    var onSelect: () -> Void = {}
    var onLongSelect: () -> Void = {}
    var onUp: () -> Void = {}
    var onDown: () -> Void = {}
    var onLeft: () -> Void = {}
    private var selectBegan: Date?
    private var statusObservation: NSKeyValueObservation?
    private var itemObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?
    private var boundPlayer: AVPlayer?

    override var canBecomeFocused: Bool { false }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var rest = Set<UIPress>()
        for press in presses {
            switch press.type {
            case .select:
                selectBegan = Date()
            case .upArrow:
                onUp()
            case .downArrow:
                onDown()
            case .leftArrow:
                onLeft()
            default:
                rest.insert(press)
            }
        }
        if !rest.isEmpty {
            super.pressesBegan(rest, with: event)
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var rest = Set<UIPress>()
        for press in presses {
            if press.type == .select {
                let elapsed = Date().timeIntervalSince(selectBegan ?? Date())
                selectBegan = nil
                if elapsed >= 0.6 {
                    onLongSelect()
                } else {
                    onSelect()
                }
            } else if press.type == .upArrow || press.type == .downArrow || press.type == .leftArrow {
                continue
            } else {
                rest.insert(press)
            }
        }
        if !rest.isEmpty {
            super.pressesEnded(rest, with: event)
        }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        selectBegan = nil
        super.pressesCancelled(presses, with: event)
    }

    func attach(_ player: AVPlayer, gravity: AVLayerVideoGravity) {
        backgroundColor = .black
        isOpaque = true
        playerLayer.backgroundColor = UIColor.black.cgColor
        playerLayer.isOpaque = true
        if playerLayer.player !== player {
            playerLayer.player = player
        }
        if playerLayer.videoGravity != gravity {
            playerLayer.videoGravity = gravity
        }
        accessibilityLabel = "Full screen player"
        if boundPlayer !== player {
            boundPlayer = player
            statusObservation = player.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] player, _ in
                Task { @MainActor in
                    self?.publishState(of: player)
                }
            }
            itemObservation = player.observe(\.currentItem, options: [.initial, .new]) { [weak self] player, _ in
                Task { @MainActor in
                    self?.watch(item: player.currentItem)
                    self?.publishState(of: player)
                }
            }
            watch(item: player.currentItem)
        }
        publishState(of: player)
    }

    private func watch(item: AVPlayerItem?) {
        itemStatusObservation = item?.observe(\.status, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self, let player = self.boundPlayer else { return }
                self.publishState(of: player)
            }
        }
    }

    private func publishState(of player: AVPlayer) {
        let state = Self.describe(player, attached: playerLayer.player === player)
        accessibilityValue = state
        if let canvas = superview as? PlayerCanvas, canvas.isAccessibilityElement {
            canvas.accessibilityValue = state
        }
    }

    /// Values the UI test reads. "detached" means this layer lost the player.
    static func describe(_ player: AVPlayer, attached: Bool) -> String {
        guard attached else { return "detached" }
        guard let item = player.currentItem else { return "no-item" }
        switch item.status {
        case .readyToPlay:
            return "ready"
        case .failed:
            return "failed"
        case .unknown:
            return "waiting"
        @unknown default:
            return "waiting"
        }
    }
}

/// StateObject needs an ObservableObject. The bridge is main-actor isolated because it owns AVPlayer.
@MainActor
private final class PlayerBridgeHolder: ObservableObject {
    let bridge = ArchivePlayerBridge()
}
