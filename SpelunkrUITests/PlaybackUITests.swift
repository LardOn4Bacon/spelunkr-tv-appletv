import XCTest

/// The full-screen layer stays attached after every way of tuning.
final class PlaybackUITests: XCTestCase {
    func testGuideSelectionKeepsThePlayerAttached() {
        let app = launch()
        let remote = XCUIRemote.shared
        remote.press(.menu)
        XCTAssertTrue(app.staticTexts["Guide"].waitForExistence(timeout: 8))

        let channels = app.buttons.matching(identifier: "guide-channel")
        XCTAssertTrue(channels.firstMatch.waitForExistence(timeout: 8))
        for _ in 0..<12 {
            if (0..<channels.count).contains(where: { channels.element(boundBy: $0).hasFocus }) {
                break
            }
            remote.press(.down)
            Thread.sleep(forTimeInterval: 0.3)
        }
        remote.press(.select)
        let guideGone = NSPredicate(format: "exists == false")
        expectation(for: guideGone, evaluatedWith: app.staticTexts["Guide"], handler: nil)
        waitForExpectations(timeout: 6)

        waitUntilReady(app)
    }

    func testNumberPadTuneKeepsThePlayerAttached() {
        let app = launch()
        let remote = XCUIRemote.shared
        press(remote, .select, whileFocused: "full-screen-player")
        press(remote, .down, whileFocused: "pad-1")
        press(remote, .right, whileFocused: "pad-4")
        press(remote, .select, whileFocused: "pad-5")
        press(remote, .down, whileFocused: "pad-5")
        press(remote, .down, whileFocused: "pad-8")
        press(remote, .select, whileFocused: "pad-0")
        press(remote, .select, whileFocused: "pad-0")
        // The banner fades a few seconds after the tune. Left brings it back.
        if !app.staticTexts["Suplex"].waitForExistence(timeout: 2) {
            remote.press(.left)
        }
        XCTAssertTrue(app.staticTexts["Suplex"].waitForExistence(timeout: 6))
        waitUntilReady(app)
    }

    func testChannelUpKeepsThePlayerAttached() {
        let app = launch()
        waitUntilReady(app)
        XCUIRemote.shared.press(.up)
        waitUntilReady(app)
    }

    func testClosingTheGuideLeavesThePlayerAttached() {
        let app = launch()
        waitUntilReady(app)
        let remote = XCUIRemote.shared
        remote.press(.menu)
        XCTAssertTrue(app.staticTexts["Guide"].waitForExistence(timeout: 8))
        remote.press(.menu)
        let guideGone = NSPredicate(format: "exists == false")
        expectation(for: guideGone, evaluatedWith: app.staticTexts["Guide"], handler: nil)
        waitForExpectations(timeout: 6)

        let view = playerView(app)
        XCTAssertTrue(view.exists)
        XCTAssertGreaterThan(view.frame.width, 1000)
        assertAttached(view)
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-interaction"]
        app.launchEnvironment = ["SPELUNKR_UI_TESTING": "0"]
        app.launch()
        return app
    }

    private func playerView(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["full-screen-player"]
    }

    private func waitUntilReady(
        _ app: XCUIApplication,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let view = playerView(app)
        XCTAssertTrue(view.waitForExistence(timeout: 8), "full-screen player view is missing", file: file, line: line)
        let deadline = Date().addingTimeInterval(25)
        while Date() < deadline, (view.value as? String) != "ready" {
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        assertAttached(view, file: file, line: line)
    }

    /// The layer must still own the player and an item. A transport failure is "failed",
    /// which is attached. "detached" and "no-item" are the white-screen states.
    private func assertAttached(
        _ view: XCUIElement,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let value = view.value as? String ?? ""
        XCTAssertNotEqual(value, "detached", "player layer lost the AVPlayer", file: file, line: line)
        XCTAssertNotEqual(value, "no-item", "player is paused with no item", file: file, line: line)
        XCTAssertTrue(
            ["ready", "waiting", "failed"].contains(value),
            "player state was \(value)",
            file: file,
            line: line
        )
    }

    private func press(
        _ remote: XCUIRemote,
        _ button: XCUIRemote.Button,
        whileFocused identifier: String,
        file: StaticString = #file,
        line: UInt = #line
    ) {
        let app = XCUIApplication()
        let target = app.descendants(matching: .any)[identifier]
        XCTAssertTrue(target.waitForExistence(timeout: 8), identifier, file: file, line: line)
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline && !target.hasFocus {
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        XCTAssertTrue(target.hasFocus, "focus was not on \(identifier)", file: file, line: line)
        remote.press(button)
    }
}
