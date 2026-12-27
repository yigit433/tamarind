import AppKit

/// The main window from outside SwiftUI, where `openWindow` is not available.
@MainActor
enum MainWindow {
    static func close() {
        for window in NSApp.windows where window.identifier?.rawValue == WindowID.main { window.close() }
    }
}
