import AVFoundation
import XCTest
@testable import Spelunkr

final class PictureModeTests: XCTestCase {
    func testPictureModeMapsGravityAndPersists() {
        let suite = "picture-mode-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)

        XCTAssertEqual(PictureMode.load(defaults: defaults), .fit)
        XCTAssertEqual(PictureMode.fit.videoGravity, .resizeAspect)
        XCTAssertEqual(PictureMode.zoom.videoGravity, .resizeAspectFill)
        XCTAssertEqual(PictureMode.stretch.videoGravity, .resize)
        XCTAssertEqual(PictureMode.fit.next, .zoom)
        XCTAssertEqual(PictureMode.zoom.next, .stretch)
        XCTAssertEqual(PictureMode.stretch.next, .fit)

        PictureMode.stretch.save(defaults: defaults)
        XCTAssertEqual(PictureMode.load(defaults: defaults), .stretch)
        PictureMode.zoom.save(defaults: defaults)
        XCTAssertEqual(PictureMode.load(defaults: defaults), .zoom)
    }
}
