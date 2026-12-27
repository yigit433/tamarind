import Foundation
import Testing
import TamarindApp
import TamarindCore

@MainActor
struct DiskSpaceMonitorTests {
    private final class FolderStore: ProjectFolderStoring {
        var folders: [URL] = []
    }

    private final class Store: DiskWarningStoring {
        var isEnabled = true
        var threshold: Int64 = 20_000_000_000
        var lastWarning: Date?
    }

    private final class Notifier: DiskWarningNotifying {
        struct Failure: Error {}
        var isPermitted = true
        var fails = false
        private(set) var warnings: [[Int64]] = []

        func requestPermission() async -> Bool { isPermitted }

        func warn(freeBytes: Int64, cleanableBytes: Int64) async throws {
            if fails { throw Failure() }
            warnings.append([freeBytes, cleanableBytes])
        }
    }

    /// Plans one Docker resource of a given size, so that nothing that large has to be on disk.
    private actor Service: CleanupServicing {
        let home: TemporaryHome
        let bytes: Int64
        private(set) var scans = 0

        init(home: TemporaryHome, bytes: Int64) {
            self.home = home
            self.bytes = bytes
        }

        func overview(projectFolders: [URL]) async throws -> CleanupOverview {
            scans += 1
            let docker = StubDocker([DockerResource(kind: .buildCache, itemIDs: ["x"], bytes: bytes)])
            return CleanupOverview(report: ScanReport(items: [], issues: []), plan: try await home.plan(docker: docker))
        }

        func clean(_ id: String, in plan: CleanupPlan, projectFolders: [URL]) async -> CleanupResult? { nil }
        func history() async throws -> [CleanupHistoryEntry] { [] }
    }

    private let home: TemporaryHome
    private let store = Store()
    private let notifier = Notifier()

    init() throws { home = try TemporaryHome() }

    private func monitor(_ service: Service, free: Int64?) -> DiskSpaceMonitor {
        DiskSpaceMonitor(
            service: service, folderStore: FolderStore(), store: store, notifier: notifier, freeBytes: { free })
    }

    @Test func warnsOnceAndThenStaysQuietForThreeDays() async {
        let service = Service(home: home, bytes: 14_000_000_000)
        let monitor = monitor(service, free: 5_000_000_000)
        let start = Date()
        await monitor.check(at: start)
        await monitor.check(at: start.addingTimeInterval(2 * 86_400))
        #expect(notifier.warnings == [[5_000_000_000, 14_000_000_000]])
        #expect(await service.scans == 1)
        await monitor.check(at: start.addingTimeInterval(3 * 86_400))
        #expect(notifier.warnings.count == 2)
    }

    @Test(arguments: [20_000_000_000, nil] as [Int64?])
    func doesNotScanWithoutLowSpace(free: Int64?) async {
        let service = Service(home: home, bytes: 14_000_000_000)
        await monitor(service, free: free).check()
        #expect(await service.scans == 0)
        #expect(notifier.warnings.isEmpty)
    }

    @Test func doesNotScanWhenOffOrNotPermitted() async {
        let service = Service(home: home, bytes: 14_000_000_000)
        let monitor = monitor(service, free: 1)
        monitor.isEnabled = false
        #expect(!store.isEnabled)
        await monitor.check()
        monitor.isEnabled = true
        notifier.isPermitted = false
        await monitor.check()
        #expect(!monitor.isPermitted)
        #expect(await service.scans == 0)
    }

    @Test func staysQuietWhenLittleCanBeCleaned() async {
        await monitor(Service(home: home, bytes: 999_999_999), free: 1).check()
        #expect(notifier.warnings.isEmpty && store.lastWarning == nil)
    }

    @Test func failedWarningIsTriedAgain() async {
        let monitor = monitor(Service(home: home, bytes: 14_000_000_000), free: 1)
        notifier.fails = true
        await monitor.check()
        #expect(store.lastWarning == nil)
        notifier.fails = false
        await monitor.check()
        #expect(notifier.warnings.count == 1)
    }

    @Test func settingsSurviveARestart() throws {
        let name = "tamarind-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = UserDefaultsDiskWarningStore(defaults: defaults)
        #expect(store.isEnabled && store.threshold == 20_000_000_000 && store.lastWarning == nil)
        #expect(DiskSpaceMonitor.thresholds.contains(store.threshold))
        store.isEnabled = false
        store.threshold = 100_000_000_000
        store.lastWarning = Date(timeIntervalSince1970: 5)
        let reread = UserDefaultsDiskWarningStore(defaults: defaults)
        #expect(!reread.isEnabled && reread.threshold == 100_000_000_000)
        #expect(reread.lastWarning == Date(timeIntervalSince1970: 5))
    }
}
