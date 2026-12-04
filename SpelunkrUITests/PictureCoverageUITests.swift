import UIKit
import XCTest

/// The picture is not under a wash, and the guide preview matches the player.
final class PictureCoverageUITests: XCTestCase {
    func testFullScreenPictureIsNotUnderAWash() {
        let app = launch()
        let remote = XCUIRemote.shared
        remote.press(.menu)
        XCTAssertTrue(app.staticTexts["Guide"].waitForExistence(timeout: 8))
        remote.press(.menu)
        let guide = app.staticTexts["Guide"]
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: guide, handler: nil)
        waitForExpectations(timeout: 6)
        // Let the banner fade so the center of the screen is only the picture.
        Thread.sleep(forTimeInterval: 5)

        let player = app.descendants(matching: .any)["full-screen-player"]
        XCTAssertTrue(player.exists)
        XCTAssertGreaterThan(player.frame.width, 1000)
        let value = player.value as? String ?? ""
        XCTAssertNotEqual(value, "detached")
        assertCenterIsNotALightWash()
    }

    func testGuidePreviewFrameMatchesThePlayer() {
        let app = launch()
        XCUIRemote.shared.press(.menu)
        let preview = app.descendants(matching: .any)["guide-preview"]
        let player = app.descendants(matching: .any)["full-screen-player"]
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        XCTAssertTrue(player.waitForExistence(timeout: 8))
        // Layout settles after the guide's first pass.
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(player.frame.origin.x, preview.frame.origin.x, accuracy: 1)
        XCTAssertEqual(player.frame.origin.y, preview.frame.origin.y, accuracy: 1)
        XCTAssertEqual(player.frame.width, preview.frame.width, accuracy: 1)
        XCTAssertEqual(player.frame.height, preview.frame.height, accuracy: 1)
    }

    func testGuideTitleStaysInsideTheScreen() {
        let app = launch()
        XCUIRemote.shared.press(.menu)
        let title = app.descendants(matching: .any)["guide-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertLessThanOrEqual(title.frame.maxX, app.frame.maxX - 48)
        XCTAssertGreaterThanOrEqual(title.frame.minX, 0)
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-interaction"]
        app.launchEnvironment = ["SPELUNKR_UI_TESTING": "0"]
        app.launch()
        return app
    }

    /// A light wash is bright and nearly flat. A picture is darker or has variation.
    private func assertCenterIsNotALightWash(file: StaticString = #file, line: UInt = #line) {
        let image = XCUIScreen.main.screenshot().image
        guard let cg = image.cgImage else {
            XCTFail("screenshot had no image", file: file, line: line)
            return
        }
        guard let data = cg.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else {
            XCTFail("screenshot had no pixels", file: file, line: line)
            return
        }
        let bytesPerPixel = max(cg.bitsPerPixel / 8, 1)
        let sample = 32
        let x0 = max(0, cg.width / 2 - sample / 2)
        let y0 = max(0, cg.height / 2 - sample / 2)
        var sum = 0.0
        var sumSquares = 0.0
        var count = 0.0
        for y in y0..<min(cg.height, y0 + sample) {
            for x in x0..<min(cg.width, x0 + sample) {
                let offset = y * cg.bytesPerRow + x * bytesPerPixel
                let red = Double(bytes[offset])
                let green = Double(bytes[offset + min(1, bytesPerPixel - 1)])
                let blue = Double(bytes[offset + min(2, bytesPerPixel - 1)])
                let luma = (red + green + blue) / 3
                sum += luma
                sumSquares += luma * luma
                count += 1
            }
        }
        let mean = sum / count
        let variance = sumSquares / count - mean * mean
        let wash = mean > 170 && variance < 80
        XCTAssertFalse(
            wash,
            "center of the picture looks like a light wash (mean \(mean), variance \(variance))",
            file: file,
            line: line
        )
    }
}
