import XCTest

/// Dials channel 500 with the Siri Remote only.
final class RemoteNumberPadTests: XCTestCase {
    func testRemoteOpensThePadAndDials500() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-interaction"]
        app.launchEnvironment = ["SPELUNKR_UI_TESTING": "0"]
        app.launch()

        let remote = XCUIRemote.shared
        // The banner is up on launch. Select on the picture opens the pad.
        remote.press(.select)
        XCTAssertTrue(app.buttons["pad-1"].waitForExistence(timeout: 8))

        // 1 is focused. Down then right is 5.
        remote.press(.down)
        remote.press(.right)
        remote.press(.select)

        // 5, down, down is 0. Two presses make 500, which commits on the third digit.
        remote.press(.down)
        remote.press(.down)
        remote.press(.select)
        remote.press(.select)

        XCTAssertTrue(app.staticTexts["Suplex"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["500"].exists)
    }
}
