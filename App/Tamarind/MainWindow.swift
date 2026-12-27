import AppKit

/// The main window from outside SwiftUI, where `openWindow` is not available.
@MainActor
enum MainWindow {
    /// Opening the running app again makes SwiftUI bring its window back, like a click in the Dock.
    static func open() {
        let configuration = NSWorkspace.OpenConfiguration()
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
    }

    static func close() {
        for window in NSApp.windows where window.identifier?.rawValue == WindowID.main { window.close() }
    }
}
