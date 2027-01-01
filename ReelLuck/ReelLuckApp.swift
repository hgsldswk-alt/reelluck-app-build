import SwiftUI

@main
struct ReelLuckApp: App {
    init() {
        if Meta.testing && ProcessInfo.processInfo.arguments.contains("-reset") {
            try? FileManager.default.removeItem(at: Meta.runDirectory.appendingPathComponent("run.json"))
        }
        CloudSync.start()
    }

    var body: some Scene {
        WindowGroup { RootView() }
    }
}
