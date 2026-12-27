import Foundation
import TamarindApp
import TamarindCleaners
import TamarindSystem

enum AppEnvironment {
    @MainActor
    static func makeSession() -> CleanupSession {
        CleanupSession(service: makeService(), folderStore: makeFolderStore(), freeBytes: freeBytes)
    }

    @MainActor
    static func makeDiskSpaceMonitor() -> DiskSpaceMonitor {
        DiskSpaceMonitor(
            service: makeService(),
            folderStore: makeFolderStore(),
            store: UserDefaultsDiskWarningStore(defaults: .standard),
            notifier: DiskWarningNotifier(),
            freeBytes: freeBytes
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

    private static func makeService() -> any CleanupServicing {
        LocalCleanupService(environment: tools, path: ProcessInfo.processInfo.environment["PATH"])
    }

    @MainActor
    private static func makeFolderStore() -> any ProjectFolderStoring {
        UserDefaultsProjectFolderStore(defaults: .standard)
    }

    private static func freeBytes() -> Int64? {
        // A fresh URL, because URLs keep the values they have read.
        let home = URL(filePath: tools.home.path(percentEncoded: false), directoryHint: .isDirectory)
        return try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage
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
