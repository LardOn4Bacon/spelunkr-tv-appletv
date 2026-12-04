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
        let preview = app.descendants(matching: .any)["guide-preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        let deadline = Date().addingTimeInterval(12)
        while Date() < deadline, (preview.value as? String) != "playing" {
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        // The preview is laid out at 480×270. Its accessibility frame can pick up
        // the guide's inset, so this checks for a small 16:9 window, not the full picture.
        XCTAssertGreaterThan(preview.frame.width, 400)
        XCTAssertLessThan(preview.frame.width, 800)
        XCTAssertEqual(preview.frame.width / preview.frame.height, 16.0 / 9.0, accuracy: 0.08)

        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "guide"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
