import AppKit
import TamarindApp

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var session: CleanupSession?
    var diskSpace: DiskSpaceMonitor?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Self.isOpenedAtLogin { MainWindow.close() }
        diskSpace?.start()
    }

    /// Whether macOS opened the app as a login item, when only the menu bar icon should appear.
    private static var isOpenedAtLogin: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    /// The menu bar shortcuts and the keep-awake timer outlive the window.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Lets a running cleanup stop cleanly, so that the history stays complete.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let session, session.isCleaning else { return .terminateNow }
        Task {
            await session.finishBeforeQuitting()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
