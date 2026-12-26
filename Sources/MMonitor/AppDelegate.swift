import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        _ = FanControlWorker.runIfRequested()
    }

    func applicationWillTerminate(_ notification: Notification) {
        FanControlSession.shared.shutdown()
    }
}
