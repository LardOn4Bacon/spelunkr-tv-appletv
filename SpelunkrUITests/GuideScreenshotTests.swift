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
        let playing = NSPredicate(format: "value == %@", "playing")
        expectation(for: playing, evaluatedWith: preview, handler: nil)
        waitForExpectations(timeout: 40)
        XCTAssertEqual(preview.frame.width, 480, accuracy: 4)
        XCTAssertEqual(preview.frame.height, 270, accuracy: 4)

        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "guide"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
