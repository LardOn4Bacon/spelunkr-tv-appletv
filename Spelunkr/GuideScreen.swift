import AVFoundation
import Combine
import SwiftUI
import SpelunkrCore

enum GuideMetrics {
    /// Overscan margin. The parent ignores the system safe area, so the guide insets itself.
    static let horizontalInset: CGFloat = 64
    static let verticalInset: CGFloat = 44
    static let channelColumnWidth: CGFloat = 300
    static let rowHeight: CGFloat = 112
    static let rowSpacing: CGFloat = 22
    static let cellHeight: CGFloat = 86
    static let cellSpacing: CGFloat = 8
    static let minimumCellWidth: CGFloat = 160
    static let rulerHeight: CGFloat = 28
    static let detailHeight: CGFloat = 56
}

struct GuideScreen: View {
    var lineup: Lineup
    var now: () -> WallTime
    var tunedChannelID: String
    var player: AVPlayer
    var canvas: PlayerCanvas
    var onTune: (String) -> Void

    @State private var zoom = GuideZoom.threeHours
    @State private var pinnedStart: WallTime?
    @State private var focusedProgram: GuideProgram?
    @FocusState private var guideFocus: String?

    var body: some View {
        let moment = now()
        let window = currentWindow(at: moment)
        let detail = focusedProgram ?? currentProgram(at: moment, window: window)
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 28) {
                GuidePreview(player: player, canvas: canvas)
                VStack(alignment: .leading, spacing: 16) {
                    header(window: window, now: moment)
                    detailStrip(detail)
                    Spacer(minLength: 0)
                }
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: 270, alignment: .topLeading)
            }
            timeRuler(window: window)
                .padding(.top, 18)
            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(height: 1)
                .padding(.top, 8)
            ScrollView {
                VStack(spacing: GuideMetrics.rowSpacing) {
                    ForEach(lineup.channelsInDialOrder, id: \.id) { channel in
                        GuideRow(
                            channel: channel,
                            programs: GuideLayout.programs(on: channel, lineup: lineup, window: window),
                            window: window,
                            now: moment,
                            isTuned: channel.id == tunedChannelID,
                            guideFocus: $guideFocus,
                            onTune: onTune,
                            onFocus: { focusedProgram = $0 }
                        )
                        .focusSection()
                    }
                }
                .padding(.vertical, 12)
            }
            .padding(.top, 8)
        }
        .padding(.horizontal, GuideMetrics.horizontalInset)
        .padding(.top, GuideMetrics.verticalInset)
        .padding(.bottom, GuideMetrics.verticalInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(red: 0.05, green: 0.06, blue: 0.09))
        .focusScope(guideScope)
        .defaultFocus($guideFocus, initialFocus(at: moment), priority: .userInitiated)
        .onAppear {
            if guideFocus == nil {
                guideFocus = initialFocus(at: moment)
            }
        }
    }

    @Namespace private var guideScope

    /// The tuned channel's program that is on right now, else that channel's label.
    private func initialFocus(at moment: WallTime) -> String {
        let window = currentWindow(at: moment)
        if let current = currentProgram(at: moment, window: window) {
            return current.id
        }
        return "channel-\(tunedChannelID)"
    }

    private func currentWindow(at moment: WallTime) -> GuideWindow {
        let start = pinnedStart ?? GuideWindow.floorToHalfHour(moment)
        return GuideWindow(start: start, zoom: zoom).clamped(to: moment)
    }

    private func currentProgram(at moment: WallTime, window: GuideWindow) -> GuideProgram? {
        guard let channel = lineup.channel(id: tunedChannelID) else { return nil }
        return GuideLayout.programs(on: channel, lineup: lineup, window: window).first { program in
            program.startsAt.unixMilliseconds <= moment.unixMilliseconds
                && program.endsAt.unixMilliseconds > moment.unixMilliseconds
        }
    }

    private func header(window: GuideWindow, now moment: WallTime) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Guide")
                .font(.system(size: 32, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
                .lineLimit(1)
                .layoutPriority(1)
            Spacer(minLength: 20)
            HStack(spacing: 8) {
                ForEach(GuideZoom.allCases, id: \.rawValue) { option in
                    Button(option == .oneHour ? "1h" : option == .threeHours ? "3h" : "6h") {
                        zoom = option
                        pinnedStart = currentWindow(at: moment).zoomed(to: option, now: moment).start
                    }
                    .buttonStyle(GuideChromeStyle(selected: option == zoom))
                }
                Button("Earlier") {
                    pinnedStart = window.shifted(byHalfHours: -1, now: moment).start
                }
                .buttonStyle(GuideChromeStyle(selected: false))
                .disabled(window.start <= GuideWindow.floorToHalfHour(moment))
                Button("Later") {
                    pinnedStart = window.shifted(byHalfHours: 1, now: moment).start
                }
                .buttonStyle(GuideChromeStyle(selected: false))
                .disabled(window.end.unixMilliseconds >= moment.unixMilliseconds + GuideWindow.lookaheadMs)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func detailStrip(_ program: GuideProgram?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text(program?.title ?? " ")
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
                .lineLimit(2)
                .truncationMode(.tail)
                .multilineTextAlignment(.leading)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            if let program {
                Text("\(GuideClock.label(program.startsAt)) – \(GuideClock.label(program.endsAt))")
                    .font(.system(size: 20, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color(red: 0.90, green: 0.70, blue: 0.36))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .frame(height: GuideMetrics.detailHeight, alignment: .center)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("guide-title")
        .accessibilityLabel(program?.title ?? "")
    }

    private func timeRuler(window: GuideWindow) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: GuideMetrics.channelColumnWidth, height: GuideMetrics.rulerHeight)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    ForEach(window.columnMarks(), id: \.unixMilliseconds) { mark in
                        let x = Double(mark.unixMilliseconds - window.start.unixMilliseconds) / Double(window.zoom.milliseconds)
                        Text(GuideClock.label(mark))
                            .font(.system(size: 16, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.62))
                            .fixedSize()
                            .offset(x: max(0, geo.size.width * x))
                    }
                }
            }
            .frame(height: GuideMetrics.rulerHeight)
        }
        .frame(height: GuideMetrics.rulerHeight)
    }
}

private struct GuideCell: Identifiable {
    var id: String
    var title: String
    var fractionX: Double
    var fractionWidth: Double
    var program: GuideProgram
}

private struct GuideRow: View {
    var channel: Channel
    var programs: [GuideProgram]
    var window: GuideWindow
    var now: WallTime
    var isTuned: Bool
    var guideFocus: FocusState<String?>.Binding
    var onTune: (String) -> Void
    var onFocus: (GuideProgram) -> Void

    var body: some View {
        HStack(spacing: 12) {
            let channelKey = "channel-\(channel.id)"
            let channelFocused = guideFocus.wrappedValue == channelKey
            Button {
                onTune(channel.id)
            } label: {
                ChannelNameLabel(channel: channel, highlighted: channelFocused)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .focused(guideFocus, equals: channelKey)
            .accessibilityIdentifier("guide-channel")
            .accessibilityValue(channelFocused ? "focused" : "idle")
            .frame(width: GuideMetrics.channelColumnWidth, height: GuideMetrics.rowHeight)

            GeometryReader { geo in
                let cells = collapsed(programs, width: geo.size.width)
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.white.opacity(0.04))
                    ForEach(window.columnMarks(), id: \.unixMilliseconds) { mark in
                        let x = Double(mark.unixMilliseconds - window.start.unixMilliseconds) / Double(window.zoom.milliseconds)
                        Rectangle()
                            .fill(Color.white.opacity(0.10))
                            .frame(width: 1, height: GuideMetrics.rowHeight)
                            .padding(.leading, geo.size.width * x)
                            .frame(width: geo.size.width, height: GuideMetrics.rowHeight, alignment: .topLeading)
                    }
                    ForEach(cells) { cell in
                        let highlighted = guideFocus.wrappedValue == cell.program.id
                        let sliceStart = window.start.unixMilliseconds + Int64(cell.fractionX * Double(window.zoom.milliseconds))
                        let sliceEnd = sliceStart + Int64(cell.fractionWidth * Double(window.zoom.milliseconds))
                        let isNow = isTuned && sliceStart <= now.unixMilliseconds && now.unixMilliseconds < sliceEnd
                        let width = max(geo.size.width * cell.fractionWidth - GuideMetrics.cellSpacing, GuideMetrics.minimumCellWidth)
                        let leading = geo.size.width * cell.fractionX
                        Button {
                            onTune(cell.program.channelID)
                        } label: {
                            Text(cell.title)
                                .font(.system(size: 20, weight: .medium, design: .rounded))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundStyle(highlighted ? Color.black : Color(red: 0.96, green: 0.94, blue: 0.90))
                                .padding(.horizontal, 14)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(highlighted
                                              ? Color(red: 0.96, green: 0.86, blue: 0.62)
                                              : Color(red: 0.18, green: 0.22, blue: 0.30))
                                )
                                .scaleEffect(highlighted ? 1.06 : 1)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .focused(guideFocus, equals: cell.program.id)
                        .accessibilityIdentifier(isNow ? "guide-now" : "guide-cell")
                        .accessibilityValue(highlighted ? "focused" : "idle")
                        .onChange(of: highlighted) { _, isOn in
                            if isOn { onFocus(cell.program) }
                        }
                        // Padding is real layout, so the focus frame sits on the cell.
                        // Offset would draw the cell in one place and focus it in another.
                        .frame(width: width, height: GuideMetrics.cellHeight)
                        .padding(.leading, leading)
                        .padding(.top, (GuideMetrics.rowHeight - GuideMetrics.cellHeight) / 2)
                        .frame(width: geo.size.width, height: GuideMetrics.rowHeight, alignment: .topLeading)
                    }
                    if let fraction = window.nowFraction(now) {
                        Rectangle()
                            .fill(Color(red: 0.90, green: 0.70, blue: 0.36))
                            .frame(width: 3, height: GuideMetrics.rowHeight)
                            .padding(.leading, geo.size.width * fraction)
                            .frame(width: geo.size.width, height: GuideMetrics.rowHeight, alignment: .topLeading)
                            .allowsHitTesting(false)
                    }
                }
            }
            .frame(height: GuideMetrics.rowHeight)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guide-row")
    }

    /// Programs narrower than the readable minimum collapse into one ellipsis cell.
    private func collapsed(_ programs: [GuideProgram], width: CGFloat) -> [GuideCell] {
        let minimum = width > 0 ? Double(GuideMetrics.minimumCellWidth / width) : 0
        var cells: [GuideCell] = []
        var bucket: [GuideProgram] = []
        func flush() {
            guard let first = bucket.first else { return }
            let start = bucket.map(\.fractionX).min() ?? first.fractionX
            let end = bucket.map { $0.fractionX + $0.fractionWidth }.max() ?? (first.fractionX + first.fractionWidth)
            let title = bucket.count == 1 ? first.title : "…"
            cells.append(GuideCell(
                id: bucket.map(\.id).joined(separator: "+"),
                title: title,
                fractionX: start,
                fractionWidth: max(0, end - start),
                program: first
            ))
            bucket = []
        }
        for program in programs {
            if program.fractionWidth >= minimum {
                flush()
                cells.append(GuideCell(
                    id: program.id,
                    title: program.title,
                    fractionX: program.fractionX,
                    fractionWidth: program.fractionWidth,
                    program: program
                ))
            } else {
                bucket.append(program)
                let start = bucket.map(\.fractionX).min() ?? 0
                let end = bucket.map { $0.fractionX + $0.fractionWidth }.max() ?? 0
                if end - start >= minimum {
                    flush()
                }
            }
        }
        flush()
        return cells
    }
}

private struct ChannelNameLabel: View {
    var channel: Channel
    var highlighted: Bool

    var body: some View {
        HStack(spacing: 16) {
            Text(channel.dial < 100 ? String(format: "%02d", channel.dial) : String(channel.dial))
                .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                .frame(minWidth: 58, alignment: .leading)
            Text(channel.name)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
        }
        .foregroundStyle(highlighted ? Color.black : Color(red: 0.96, green: 0.94, blue: 0.90))
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(highlighted
                      ? Color(red: 0.96, green: 0.86, blue: 0.62)
                      : Color.white.opacity(0.08))
        )
    }
}

private struct GuideChromeStyle: ButtonStyle {
    var selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        GuideChromeBody(configuration: configuration, selected: selected)
    }
}

private struct GuideChromeBody: View {
    @Environment(\.isFocused) private var focused
    var configuration: ButtonStyleConfiguration
    var selected: Bool

    var body: some View {
        configuration.label
            .foregroundStyle(focused ? Color.black : Color(red: 0.96, green: 0.94, blue: 0.90))
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(focused
                          ? Color(red: 0.96, green: 0.86, blue: 0.62)
                          : Color.white.opacity(selected ? 0.16 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(focused ? Color.black.opacity(0.35) : Color.clear, lineWidth: 2)
            )
    }
}

/// The rounded frame. The shared player view is placed in this view's bounds.
private struct GuidePreview: View {
    var player: AVPlayer
    var canvas: PlayerCanvas
    @State private var playing = false

    var body: some View {
        PreviewAnchor(canvas: canvas, playing: playing)
            .frame(width: 480, height: 270)
            .onReceive(Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()) { _ in
                let nowPlaying = player.timeControlStatus == .playing
                if nowPlaying != playing {
                    playing = nowPlaying
                }
            }
    }
}

private struct PreviewAnchor: UIViewRepresentable {
    var canvas: PlayerCanvas
    var playing: Bool

    func makeUIView(context: Context) -> PreviewAnchorView {
        let view = PreviewAnchorView()
        view.canvas = canvas
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "guide-preview"
        view.accessibilityLabel = "Live preview"
        view.backgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 1)
        view.layer.cornerRadius = 14
        view.clipsToBounds = true
        return view
    }

    func updateUIView(_ view: PreviewAnchorView, context: Context) {
        view.canvas = canvas
        view.accessibilityValue = playing ? "playing" : "waiting"
        view.setNeedsLayout()
    }
}

private final class PreviewAnchorView: UIView {
    weak var canvas: PlayerCanvas?

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let canvas, window != nil, canvas.window != nil, bounds.width > 1 else { return }
        canvas.previewFrame = convert(bounds, to: canvas)
        canvas.layoutIfNeeded()
    }
}

enum GuideClock {
    static func label(_ time: WallTime) -> String {
        let date = Date(timeIntervalSince1970: Double(time.unixMilliseconds) / 1_000)
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }
}
