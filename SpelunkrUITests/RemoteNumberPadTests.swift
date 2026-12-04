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
        // Select while the banner is up opens the pad.
        remote.press(.select)

        let one = app.buttons["pad-1"]
        XCTAssertTrue(one.waitForExistence(timeout: 8))
        let focused = NSPredicate(format: "hasFocus == true")
        expectation(for: focused, evaluatedWith: one, handler: nil)
        waitForExpectations(timeout: 4)

        // 1, down, right is 5.
        remote.press(.down)
        Thread.sleep(forTimeInterval: 0.35)
        remote.press(.right)
        Thread.sleep(forTimeInterval: 0.35)
        remote.press(.select)
        Thread.sleep(forTimeInterval: 0.35)

        // 5, down, down is 0. The third digit commits 500.
        remote.press(.down)
        Thread.sleep(forTimeInterval: 0.35)
        remote.press(.down)
        Thread.sleep(forTimeInterval: 0.35)
        remote.press(.select)
        Thread.sleep(forTimeInterval: 0.35)
        remote.press(.select)

        XCTAssertTrue(app.staticTexts["Suplex"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["500"].exists)
    }
}
