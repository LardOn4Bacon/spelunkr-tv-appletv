import XCTest

/// Dials channel 500 with the Siri Remote only.
final class RemoteNumberPadTests: XCTestCase {
    func testRemoteOpensThePadAndDials500() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-interaction"]
        app.launchEnvironment = ["SPELUNKR_UI_TESTING": "0"]
        app.launch()

        let remote = XCUIRemote.shared
        let picture = app.buttons["picture-surface"]
        XCTAssertTrue(picture.waitForExistence(timeout: 8))
        // The picture is the default focus. If the banner took it, Down
        // moves onto the picture without changing the channel.
        if !picture.hasFocus {
            remote.press(.down)
            Thread.sleep(forTimeInterval: 0.4)
        }
        // Select while the banner is up opens the pad. If the banner had
        // already faded, that press only brings it back, so press once more.
        remote.press(.select)
        if !app.buttons["pad-1"].waitForExistence(timeout: 2) {
            remote.press(.select)
        }

        let one = app.buttons["pad-1"]
        XCTAssertTrue(one.waitForExistence(timeout: 4), app.debugDescription)
        let focused = NSPredicate(format: "hasFocus == true")
        expectation(for: focused, evaluatedWith: one, handler: nil)
        waitForExpectations(timeout: 4)

        // 1, down, right is 5.
        move(remote, .down, onto: "pad-4")
        move(remote, .right, onto: "pad-5")
        remote.press(.select)

        // 5, down, down is 0. The third digit commits 500.
        move(remote, .down, onto: "pad-8")
        move(remote, .down, onto: "pad-0")
        remote.press(.select)
        remote.press(.select)

        let digits = app.staticTexts["pad-digits"].label
        XCTAssertTrue(app.staticTexts["Suplex"].waitForExistence(timeout: 8), "digits were \(digits). \(app.debugDescription)")
        XCTAssertTrue(app.staticTexts["500"].exists, app.debugDescription)
    }

    private func move(_ remote: XCUIRemote, _ button: XCUIRemote.Button, onto identifier: String) {
        remote.press(button)
        let target = XCUIApplication().buttons[identifier]
        let focused = NSPredicate(format: "hasFocus == true")
        expectation(for: focused, evaluatedWith: target, handler: nil)
        waitForExpectations(timeout: 3)
    }
}
