import SwiftUI
@_exported import SpelunkrCore

@main
struct SpelunkrApp: App {
    private static var runningUnderTests: Bool {
        let info = ProcessInfo.processInfo
        return info.arguments.contains("-ui-testing") || info.environment["SPELUNKR_UI_TESTING"] == "1"
    }

    var body: some Scene {
        WindowGroup {
            if Self.runningUnderTests {
                Color.black
            } else {
                PlayerScreen()
            }
        }
    }
}
