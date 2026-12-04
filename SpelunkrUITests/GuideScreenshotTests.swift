import XCTest

/// Opens the guide with the remote and keeps a 1920x1080 screenshot.
final class GuideScreenshotTests: XCTestCase {
    func testGuideScreenshot() {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-interaction"]
        app.launchEnvironment = ["SPELUNKR_UI_TESTING": "0"]
        app.launch()

        XCUIRemote.shared.press(.menu)
        XCTAssertTrue(app.staticTexts["Guide"].waitForExistence(timeout: 10))

        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "guide"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
