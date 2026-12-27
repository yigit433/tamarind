import SwiftUI
import TamarindApp
import TamarindCore

extension SystemSwitch {
    var title: LocalizedStringKey {
        switch self {
        case .darkMode: "Dark Mode"
        case .keepAwake: "Keep Awake"
        case .hideDesktopIcons: "Hide Desktop Icons"
        case .mute: "Mute Sound"
        }
    }

    var detail: LocalizedStringKey {
        switch self {
        case .darkMode: "Changes the system appearance"
        case .keepAwake: "Keeps the display from sleeping"
        case .hideDesktopIcons: "For presentations and screen sharing"
        case .mute: "Mutes the current output device"
        }
    }

    var symbol: String {
        switch self {
        case .darkMode: "moon.fill"
        case .keepAwake: "cup.and.saucer.fill"
        case .hideDesktopIcons: "menubar.dock.rectangle"
        case .mute: "speaker.slash.fill"
        }
    }
}

extension QuickMode {
    var title: LocalizedStringKey {
        switch self {
        case .presentation: "Present"
        case .focus: "Focus"
        case .cleaning: "Keyboard Cleaning"
        }
    }

    var hint: LocalizedStringKey {
        switch self {
        case .presentation: "Keeps the display awake and hides desktop icons"
        case .focus: "Turns on dark mode and mutes the sound"
        case .cleaning: "Locks the keyboard and the trackpad so you can wipe them"
        }
    }

    var symbol: String {
        switch self {
        case .presentation: "play.rectangle"
        case .focus: "scope"
        case .cleaning: "keyboard"
        }
    }
}

extension ControlError {
    var title: LocalizedStringKey {
        switch self {
        case .accessibilityNeeded: "Allow Tamarind under Privacy & Security → Accessibility, then try again."
        case .automationNeeded: "Allow Tamarind under Privacy & Security → Automation, then try again."
        case .unsupported: "This output device cannot be muted here."
        case .failed: "Could not be changed"
        }
    }

    var settingsURL: URL? {
        let pane = "x-apple.systempreferences:com.apple.preference.security?Privacy_"
        return switch self {
        case .accessibilityNeeded: URL(string: pane + "Accessibility")
        case .automationNeeded: URL(string: pane + "Automation")
        case .unsupported, .failed: nil
        }
    }
}
