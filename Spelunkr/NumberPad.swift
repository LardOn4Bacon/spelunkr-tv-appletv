import SwiftUI

struct NumberPad: View {
    var digits: String
    var hint: String?
    var onDigit: (Int) -> Void
    var onBackspace: () -> Void
    var onConfirm: () -> Void

    @FocusState private var focusedKey: String?

    private let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "⌫", "0", "OK"]

    var body: some View {
        VStack(alignment: .trailing, spacing: 14) {
            Text(digits.isEmpty ? "—" : digits)
                .font(.system(size: 42, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityIdentifier("pad-digits")
            if let hint {
                Text(hint)
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(red: 0.95, green: 0.55, blue: 0.42))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(88), spacing: 10), count: 3), spacing: 10) {
                ForEach(keys, id: \.self) { key in
                    Button(key) {
                        switch key {
                        case "⌫":
                            onBackspace()
                        case "OK":
                            onConfirm()
                        default:
                            if let digit = Int(key) {
                                onDigit(digit)
                            }
                        }
                    }
                    .buttonStyle(PadKeyStyle())
                    .focused($focusedKey, equals: key)
                    .accessibilityIdentifier("pad-\(key)")
                }
            }
        }
        .padding(22)
        .background(Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.94), in: RoundedRectangle(cornerRadius: 18))
        .accessibilityIdentifier("number-pad")
        .onAppear { focusedKey = "1" }
        .defaultFocus($focusedKey, "1")
    }
}

private struct PadKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PadKeyBody(configuration: configuration)
    }
}

private struct PadKeyBody: View {
    @Environment(\.isFocused) private var focused
    var configuration: ButtonStyleConfiguration

    var body: some View {
        configuration.label
            .font(.system(size: 28, weight: .semibold, design: .rounded))
            .frame(width: 88, height: 64)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(focused
                          ? Color(red: 0.90, green: 0.70, blue: 0.36)
                          : Color.white.opacity(0.10))
            )
            .foregroundStyle(focused ? Color.black : Color(red: 0.96, green: 0.94, blue: 0.90))
    }
}
