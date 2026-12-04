import XCTest

/// The guide shows its own highlight and moves it with the remote.
final class GuideFocusUITests: XCTestCase {
    func testGuideFocusStartsOnTheCurrentProgramAndMoves() {
        let app = launch()
        XCUIRemote.shared.press(.menu)
        let now = app.descendants(matching: .any)["guide-now"]
        XCTAssertTrue(now.waitForExistence(timeout: 8))
        let focused = NSPredicate(format: "hasFocus == true")
        expectation(for: focused, evaluatedWith: now, handler: nil)
        waitForExpectations(timeout: 4)
        XCTAssertEqual(now.value as? String, "focused")

        let start = now.frame
        XCUIRemote.shared.press(.down)
        Thread.sleep(forTimeInterval: 0.5)
        let afterDown = focusedGridCell(in: app)
        XCTAssertNotNil(afterDown)
        XCTAssertFalse(now.hasFocus)
        XCTAssertNotEqual(afterDown?.frame.origin.y ?? start.origin.y, start.origin.y, accuracy: 1)

        let downFrame = afterDown?.frame ?? start
        XCUIRemote.shared.press(.right)
        Thread.sleep(forTimeInterval: 0.5)
        let afterRight = focusedGridCell(in: app)
        XCTAssertNotNil(afterRight)
        XCTAssertEqual(afterRight?.value as? String, "focused")
        XCTAssertNotEqual(afterRight?.frame.origin.x ?? downFrame.origin.x, downFrame.origin.x, accuracy: 1)
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-interaction"]
        app.launchEnvironment = ["SPELUNKR_UI_TESTING": "0"]
        app.launch()
        return app
    }

    private func focusedGridCell(in app: XCUIApplication) -> XCUIElement? {
        for identifier in ["guide-now", "guide-cell", "guide-channel"] {
            let matches = app.descendants(matching: .any).matching(identifier: identifier)
            let count = min(matches.count, 80)
            for index in 0..<count {
                let element = matches.element(boundBy: index)
                if element.hasFocus { return element }
            }
        }
        return nil
    }
}
