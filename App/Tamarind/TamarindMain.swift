import SwiftUI
import TamarindApp

@main
struct TamarindMain: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @AppStorage(PreferenceKey.showsMenuBarIcon) private var showsMenuBarIcon = true
    @State private var session: CleanupSession
    @State private var controls: ControlPanel
    @State private var launchAtLogin = AppEnvironment.makeLaunchAtLogin()
    @State private var updater = Updater()
    private let lockOverlay: LockOverlay

    init() {
        let session = AppEnvironment.makeSession()
        let controls = AppEnvironment.makeControls()
        _session = State(initialValue: session)
        _controls = State(initialValue: controls)
        lockOverlay = LockOverlay(controls: controls)
        appDelegate.session = session
    }

    var body: some Scene {
        Window(Text(verbatim: "Tamarind"), id: WindowID.main) {
            MainView(session: session, controls: controls)
        }
        .defaultSize(width: 900, height: 620)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Tamarind", action: AboutPanel.show)
                UpdateButton(updater: updater)
            }
        }

        MenuBarExtra(isInserted: $showsMenuBarIcon) {
            MenuBarView(session: session, controls: controls)
        } label: {
            Image("MenuBarIcon").accessibilityLabel(Text(verbatim: "Tamarind"))
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(session: session, launchAtLogin: launchAtLogin, updater: updater)
        }
    }
}

enum WindowID {
    static let main = "main"
}

enum PreferenceKey {
    static let showsMenuBarIcon = "showsMenuBarIcon"
}
