import SwiftUI
@_exported import SpelunkrCore

@main
struct SpelunkrApp: App {
    private static var runningUnderTests: Bool {
        let info = ProcessInfo.processInfo
        // UI tests pass this so the real guide is on screen. Unit tests keep the black host.
        if info.arguments.contains("-ui-interaction") { return false }
        return info.arguments.contains("-ui-testing") || info.environment["SPELUNKR_UI_TESTING"] == "1"
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if Self.runningUnderTests {
                    Color.black
                } else {
                    PlayerScreen()
                }
            }
            .background(Color.black.ignoresSafeArea())
        }
    }
}
