import AppKit
import SwiftUI

/// Entry point: the same executable also runs as the session guardian (no window, no Dock).
@main
enum Main {
    static func main() {
        SessionGuardian.runIfRequested()
        KeyveilApp.main()
    }
}

struct KeyveilApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Keyveil", id: "main") {
            ContentView(session: appDelegate.session)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let session = CleaningSession()

    func applicationWillFinishLaunching(_ notification: Notification) {
        #if DEBUG
        DebugSnapshot.runIfRequested()
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        // Never leave brightness at 0 or input blocked.
        session.stop()
    }
}
