import SwiftUI
import SpelunkrCore

struct GuideScreen: View {
    var lineup: Lineup
    var now: () -> WallTime
    var tunedChannelID: String
    var onTune: (String) -> Void

    @State private var zoom = GuideZoom.threeHours
    @State private var pinnedStart: WallTime?

    var body: some View {
        let moment = now()
        let window = currentWindow(at: moment)
        VStack(alignment: .leading, spacing: 12) {
            header(window: window, now: moment)
            timeRuler(window: window)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(lineup.channelsInDialOrder, id: \.id) { channel in
                        GuideRow(
                            channel: channel,
                            programs: GuideLayout.programs(on: channel, lineup: lineup, window: window),
                            window: window,
                            now: moment,
                            isTuned: channel.id == tunedChannelID,
                            onTune: onTune
                        )
                        .focusSection()
                    }
                }
                .padding(.bottom, 24)
            }
        }
        .padding(.horizontal, 36)
        .padding(.top, 28)
        .background(Color(red: 0.05, green: 0.06, blue: 0.09))
    }

    private func currentWindow(at moment: WallTime) -> GuideWindow {
        let start = pinnedStart ?? GuideWindow.floorToHalfHour(moment)
        return GuideWindow(start: start, zoom: zoom).clamped(to: moment)
    }

    private func header(window: GuideWindow, now moment: WallTime) -> some View {
        HStack(spacing: 16) {
            Text("Guide")
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
            Spacer()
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
    }

    private func timeRuler(window: GuideWindow) -> some View {
        HStack(spacing: 0) {
            Color.clear.frame(width: GuideRow.labelWidth)
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    ForEach(window.columnMarks(), id: \.unixMilliseconds) { mark in
                        let x = Double(mark.unixMilliseconds - window.start.unixMilliseconds) / Double(window.zoom.milliseconds)
                        Text(GuideClock.label(mark))
                            .font(.system(size: 16, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.55))
                            .offset(x: geo.size.width * x)
                    }
                }
            }
            .frame(height: 24)
        }
    }
}

private struct GuideRow: View {
    var channel: Channel
    var programs: [GuideProgram]
    var window: GuideWindow
    var now: WallTime
    var isTuned: Bool
    var onTune: (String) -> Void

    static let labelWidth: CGFloat = 250

    var body: some View {
        HStack(spacing: 0) {
            Button {
                onTune(channel.id)
            } label: {
                HStack(spacing: 10) {
                    Text(channel.dial < 100 ? String(format: "%02d", channel.dial) : String(channel.dial))
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(Color(red: 0.90, green: 0.70, blue: 0.36))
                    Text(channel.name)
                        .font(.system(size: 22, weight: .medium, design: .rounded))
                        .lineLimit(1)
                        .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .buttonStyle(GuideChromeStyle(selected: isTuned))
            .frame(width: Self.labelWidth, height: 72)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.04))
                    ForEach(window.columnMarks(), id: \.unixMilliseconds) { mark in
                        let x = Double(mark.unixMilliseconds - window.start.unixMilliseconds) / Double(window.zoom.milliseconds)
                        Rectangle()
                            .fill(Color.white.opacity(0.10))
                            .frame(width: 1)
                            .offset(x: geo.size.width * x)
                    }
                    ForEach(window.tickMarks().filter { $0.unixMilliseconds % GuideWindow.halfHourMs != 0 }, id: \.unixMilliseconds) { mark in
                        let x = Double(mark.unixMilliseconds - window.start.unixMilliseconds) / Double(window.zoom.milliseconds)
                        Rectangle()
                            .fill(Color.white.opacity(0.05))
                            .frame(width: 1)
                            .offset(x: geo.size.width * x)
                    }
                    ForEach(programs) { program in
                        Button {
                            onTune(program.channelID)
                        } label: {
                            Text(program.title)
                                .font(.system(size: 18, weight: .medium, design: .rounded))
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        }
                        .buttonStyle(GuideProgramStyle())
                        .frame(width: max(geo.size.width * program.fractionWidth - 4, 12), height: 56)
                        .offset(x: geo.size.width * program.fractionX + 2)
                    }
                    if let fraction = window.nowFraction(now) {
                        Rectangle()
                            .fill(Color(red: 0.90, green: 0.70, blue: 0.36))
                            .frame(width: 3)
                            .offset(x: geo.size.width * fraction)
                            .allowsHitTesting(false)
                    }
                }
            }
            .frame(height: 72)
        }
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
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(focused
                          ? Color(red: 0.90, green: 0.70, blue: 0.36)
                          : Color.white.opacity(selected ? 0.16 : 0.08))
            )
            .foregroundStyle(focused ? Color.black : Color(red: 0.96, green: 0.94, blue: 0.90))
    }
}

private struct GuideProgramStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        GuideProgramBody(configuration: configuration)
    }
}

private struct GuideProgramBody: View {
    @Environment(\.isFocused) private var focused
    var configuration: ButtonStyleConfiguration

    var body: some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(focused
                          ? Color(red: 0.90, green: 0.70, blue: 0.36)
                          : Color(red: 0.18, green: 0.22, blue: 0.30))
            )
            .foregroundStyle(focused ? Color.black : Color(red: 0.96, green: 0.94, blue: 0.90))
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
