import XCTest

/// Banner fade, lower-third layout, and the guide's live preview.
final class BannerGuideUITests: XCTestCase {
    func testBannerHidesFiveSecondsAfterLaunchWithNoInput() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-interaction"]
        app.launchEnvironment = ["SPELUNKR_UI_TESTING": "0"]
        app.launch()

        // No remote input. The fade is 4 seconds from launch, so 5 seconds later it is gone.
        Thread.sleep(forTimeInterval: 5)
        XCTAssertFalse(app.descendants(matching: .any)["channel-banner"].exists)
        XCTAssertFalse(app.buttons["numbers-button"].exists && app.buttons["numbers-button"].hasFocus)
        XCTAssertTrue(app.descendants(matching: .any)["full-screen-player"].hasFocus)
    }

    func testBannerButtonsSitInsideTheBar() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-interaction"]
        app.launchEnvironment = ["SPELUNKR_UI_TESTING": "0"]
        app.launch()

        // Left is what moves onto the banner. Focus on a button keeps the bar up.
        XCUIRemote.shared.press(.left)
        let bar = app.descendants(matching: .any)["channel-banner"]
        XCTAssertTrue(bar.waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["numbers-button"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["numbers-button"].hasFocus)

        XCTAssertLessThan(bar.frame.width, 900)
        XCTAssertGreaterThan(bar.frame.minX, 40)
        XCTAssertLessThan(bar.frame.maxX, app.frame.width - 40)
        let barFrame = bar.frame.insetBy(dx: -2, dy: -2)
        for identifier in ["numbers-button", "last-button", "picture-button"] {
            let button = app.buttons[identifier]
            XCTAssertTrue(button.exists, identifier)
            XCTAssertTrue(barFrame.contains(button.frame), "\(identifier) \(button.frame) is outside \(bar.frame)")
        }

        XCUIRemote.shared.press(.select)
        let pad = app.descendants(matching: .any)["number-pad"]
        XCTAssertTrue(pad.waitForExistence(timeout: 4))
        XCTAssertLessThan(pad.frame.width, 900)
        XCTAssertGreaterThan(pad.frame.minX, 40)
        XCTAssertLessThan(pad.frame.maxX, app.frame.width - 40)

        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "banner"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
