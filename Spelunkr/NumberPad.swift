import SwiftUI

struct NumberPad: View {
    var digits: String
    var hint: String?
    var onDigit: (Int) -> Void
    var onBackspace: () -> Void
    var onConfirm: () -> Void

    @FocusState private var focusedKey: String?

    private let rows = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["⌫", "0", "OK"],
    ]

    var body: some View {
        VStack(alignment: .trailing, spacing: 14) {
            Text(digits.isEmpty ? "—" : digits)
                .font(.system(size: 42, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(Color(red: 0.96, green: 0.94, blue: 0.90))
                .frame(minWidth: 72, alignment: .trailing)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("pad-digits")
            if let hint {
                Text(hint)
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(red: 0.95, green: 0.55, blue: 0.42))
            }
            VStack(spacing: 10) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 10) {
                        ForEach(row, id: \.self) { key in
                            Button(key) {
                                press(key)
                            }
                            .buttonStyle(PadKeyStyle())
                            .focused($focusedKey, equals: key)
                            .onMoveCommand { direction in
                                if let next = neighbor(of: key, moving: direction) {
                                    focusedKey = next
                                }
                            }
                            .accessibilityIdentifier("pad-\(key)")
                        }
                    }
                }
            }
        }
        .padding(22)
        .fixedSize(horizontal: true, vertical: true)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.94))
                .accessibilityIdentifier("number-pad")
        )
        .focusSection()
        .onAppear { focusedKey = "1" }
        .defaultFocus($focusedKey, "1")
    }

    private func press(_ key: String) {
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

    /// Remote moves stay on the grid. A lazy grid was dropping Down between rows.
    private func neighbor(of key: String, moving direction: MoveCommandDirection) -> String? {
        guard let row = rows.firstIndex(where: { $0.contains(key) }),
              let column = rows[row].firstIndex(of: key) else { return nil }
        let target: (row: Int, column: Int)
        switch direction {
        case .left: target = (row, column - 1)
        case .right: target = (row, column + 1)
        case .up: target = (row - 1, column)
        case .down: target = (row + 1, column)
        default: return nil
        }
        guard rows.indices.contains(target.row), rows[target.row].indices.contains(target.column) else { return nil }
        return rows[target.row][target.column]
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
