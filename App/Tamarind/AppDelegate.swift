import AppKit
import TamarindApp

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var session: CleanupSession?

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
