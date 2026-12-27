import Foundation
import TamarindApp
import TamarindCleaners
import TamarindSystem

enum AppEnvironment {
    @MainActor
    static func makeSession() -> CleanupSession {
        let tools = tools
        return CleanupSession(
            service: LocalCleanupService(
                environment: tools, path: ProcessInfo.processInfo.environment["PATH"]),
            folderStore: UserDefaultsProjectFolderStore(defaults: .standard),
            freeBytes: {
                let values = try? tools.home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
                return values?.volumeAvailableCapacityForImportantUsage
            }
        )
    }

    @MainActor
    static func makeLaunchAtLogin() -> LaunchAtLogin {
        LaunchAtLogin(item: MainAppLoginItem())
    }

    @MainActor
    static func makeControls() -> ControlPanel {
        ControlPanel(
            darkMode: DarkModeControl(),
            keepAwake: DisplayAwakeControl(),
            hideDesktopIcons: DesktopIconsControl(),
            mute: MuteControl(),
            actions: LocalSystemActions(),
            inputLock: LocalInputLock()
        )
    }

    private static var tools: ToolEnvironment {
        #if DEBUG
        // Lets a debug build clean a throwaway home instead of the user's.
        if let home = ProcessInfo.processInfo.environment["TAMARIND_HOME"] {
            return ToolEnvironment(home: URL(filePath: home, directoryHint: .isDirectory), variables: [:])
        }
        #endif
        return .current
    }
}
