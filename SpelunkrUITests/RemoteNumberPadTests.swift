import XCTest

/// Dials channel 500 with the Siri Remote only.
final class RemoteNumberPadTests: XCTestCase {
    func testRemoteOpensThePadAndDials500() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-interaction"]
        app.launchEnvironment = ["SPELUNKR_UI_TESTING": "0"]
        app.launch()

        let remote = XCUIRemote.shared
        // Focus stays on the picture. Select there opens the pad.
        press(remote, .select, whileFocused: "full-screen-player")

        // 1 is focused. Down, right is 5.
        press(remote, .down, whileFocused: "pad-1")
        press(remote, .right, whileFocused: "pad-4")
        press(remote, .select, whileFocused: "pad-5")

        // 5, down, down is 0. The third digit commits 500.
        press(remote, .down, whileFocused: "pad-5")
        press(remote, .down, whileFocused: "pad-8")
        press(remote, .select, whileFocused: "pad-0")
        press(remote, .select, whileFocused: "pad-0")

        // The banner fades a few seconds after the tune. Left brings the name back.
        if !app.staticTexts["Suplex"].waitForExistence(timeout: 2) {
            remote.press(.left)
        }
        XCTAssertTrue(app.staticTexts["Suplex"].waitForExistence(timeout: 6), focusReport())
        XCTAssertTrue(app.staticTexts["500"].exists, focusReport())
    }

    /// Fails with the identifier that actually has focus, before the press.
    private func press(
        _ remote: XCUIRemote,
        _ button: XCUIRemote.Button,
        whileFocused identifier: String,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let app = XCUIApplication()
        let target = app.descendants(matching: .any)[identifier]
        XCTAssertTrue(
            target.waitForExistence(timeout: 8),
            "\(identifier) was not on screen before \(button). \(focusReport())",
            file: file,
            line: line
        )
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline && !target.hasFocus {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertTrue(
            target.hasFocus,
            "expected focus on \(identifier) before \(button), focus was on \(focusReport())",
            file: file,
            line: line
        )
        remote.press(button)
    }

    private func focusReport() -> String {
        let app = XCUIApplication()
        let focused = app.buttons.allElementsBoundByIndex.compactMap { button -> String? in
            guard button.hasFocus else { return nil }
            let name = button.identifier.isEmpty ? button.label : button.identifier
            return "\(name) [\(button.label)]"
        }
        if focused.isEmpty {
            return "no focused button"
        }
        return focused.joined(separator: ", ")
    }
}
