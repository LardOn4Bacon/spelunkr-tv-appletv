import SwiftUI

/// Original break card. A short row of ticks stands in for a channel mark.
struct BumperCardView: View {
    var dialLabel: String
    var channelName: String
    var card: BumperCard

    var body: some View {
        ZStack {
            Color(red: 0.08, green: 0.09, blue: 0.13)
            VStack(spacing: 28) {
                TickRow()
                Text("UP NEXT")
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .tracking(8)
                    .foregroundStyle(Color(red: 0.90, green: 0.70, blue: 0.36))
                Text(card.nextTitle)
                    .font(.system(size: 52, weight: .medium, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
                    .padding(.horizontal, 80)
                Text(Self.clock(card.remainingSeconds))
                    .font(.system(size: 32, weight: .regular, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.72))
                Text("\(dialLabel)  \(channelName)")
                    .font(.system(size: 22, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Up next, \(card.nextTitle)")
    }

    private static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct TuningCardView: View {
    var dialLabel: String
    var channelName: String
    var title: String
    var attempt: Int = 0

    var body: some View {
        ZStack {
            Color.black
            TimelineView(.animation(minimumInterval: 1.0 / 12.0)) { timeline in
                SnowField(tick: timeline.date.timeIntervalSinceReferenceDate)
            }
            VStack(spacing: 18) {
                Text(attempt == 0 ? "Tuning…" : "Retrying…")
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white)
                Text(title)
                    .font(.system(size: 28, weight: .regular, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.8))
                Text("\(dialLabel)  \(channelName)")
                    .font(.system(size: 22, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.55))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("Tuning \(title)")
    }
}

struct FailureCardView: View {
    var card: FailureCard

    var body: some View {
        ZStack {
            Color(red: 0.10, green: 0.07, blue: 0.08)
            VStack(spacing: 22) {
                Text("Could not play this tape")
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(red: 0.95, green: 0.55, blue: 0.42))
                Text(card.tapeTitle)
                    .font(.system(size: 28, weight: .regular, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.85))
                Text("Tried again. The schedule continues with \(card.nextTitle).")
                    .font(.system(size: 24, weight: .regular, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 100)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("Could not play this tape. Next, \(card.nextTitle)")
    }
}

struct OffAirCardView: View {
    var card: OffAirCard

    var body: some View {
        ZStack {
            Color.black
            VStack(spacing: 16) {
                Text("Off the air")
                    .font(.system(size: 40, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white)
                Text(card.firstTitle)
                    .font(.title2)
                    .foregroundStyle(Color.white.opacity(0.7))
            }
        }
    }
}

private struct TickRow: View {
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<14, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(index % 4 == 0
                          ? Color(red: 0.90, green: 0.70, blue: 0.36)
                          : Color.white.opacity(0.28))
                    .frame(width: index % 4 == 0 ? 6 : 3, height: index % 4 == 0 ? 28 : 16)
            }
        }
    }
}

private struct SnowField: View {
    var tick: TimeInterval

    var body: some View {
        Canvas { context, size in
            var rng = SplitMix64(seed: UInt64(tick * 12) &* 0x9E3779B97F4A7C15)
            let width = max(Int(size.width), 1)
            let height = max(Int(size.height), 1)
            for _ in 0..<220 {
                let x = Double(rng.next() % UInt64(width))
                let y = Double(rng.next() % UInt64(height))
                let speck = Double(rng.next() % 3 + 1)
                let rect = CGRect(x: x, y: y, width: speck, height: speck)
                let shade = Double(rng.next() % 50) / 100 + 0.25
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(shade)))
            }
            var scan = 0
            while scan < height {
                let band = CGRect(x: 0, y: CGFloat(scan), width: CGFloat(width), height: 1)
                context.fill(Path(band), with: .color(.white.opacity(0.045)))
                scan += 6
            }
        }
        .allowsHitTesting(false)
    }
}

private struct SplitMix64 {
    var state: UInt64

    init(seed: UInt64) {
        state = seed == 0 ? 0xA0761D6478BD642F : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
