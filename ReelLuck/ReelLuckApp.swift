import SwiftUI

@main
struct ReelLuckApp: App {
    init() {
        if ProcessInfo.processInfo.arguments.contains("-reset") {
            let dir = URL.applicationSupportDirectory.appendingPathComponent("ReelLuck", isDirectory: true)
            try? FileManager.default.removeItem(at: dir)
        }
        CloudSync.start()
    }

    var body: some Scene {
        WindowGroup { RootView() }
    }
}
