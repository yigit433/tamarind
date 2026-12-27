import Foundation
import Observation

@MainActor
public protocol DiskWarningNotifying: AnyObject {
    /// Asks the user the first time and returns the earlier answer after that.
    func requestPermission() async -> Bool
    func warn(freeBytes: Int64, cleanableBytes: Int64) async throws
}

/// Warns when the disk is running full and there is something worth cleaning. Deletes nothing.
@MainActor
@Observable
public final class DiskSpaceMonitor {
    public static let thresholds: [Int64] = [10, 20, 50, 100].map { $0 * 1_000_000_000 }

    public var isEnabled: Bool { didSet { store.isEnabled = isEnabled } }
    public var threshold: Int64 { didSet { store.threshold = threshold } }
    /// `false` once the user has turned notifications off for the app.
    public private(set) var isPermitted = true

    private static let checkInterval = Duration.seconds(60 * 60)
    private static let quietPeriod: TimeInterval = 3 * 24 * 60 * 60
    private static let minimumCleanableBytes: Int64 = 1_000_000_000

    private let service: any CleanupServicing
    private let folderStore: any ProjectFolderStoring
    private let store: any DiskWarningStoring
    private let notifier: any DiskWarningNotifying
    private let readFreeBytes: () -> Int64?
    private var isChecking = false
    private var task: Task<Void, Never>?

    public init(
        service: any CleanupServicing,
        folderStore: any ProjectFolderStoring,
        store: any DiskWarningStoring,
        notifier: any DiskWarningNotifying,
        freeBytes: @escaping () -> Int64?
    ) {
        self.service = service
        self.folderStore = folderStore
        self.store = store
        self.notifier = notifier
        self.readFreeBytes = freeBytes
        self.isEnabled = store.isEnabled
        self.threshold = store.threshold
    }

    /// Checks now and then every hour while the app runs.
    public func start() {
        task?.cancel()
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.check()
                try? await Task.sleep(for: Self.checkInterval)
            }
        }
    }

    public func refreshPermission() async {
        if isEnabled { isPermitted = await notifier.requestPermission() }
    }

    /// Scans only when space is low, because a scan reads many files.
    public func check(at date: Date = Date()) async {
        guard isEnabled, !isChecking, let freeBytes = readFreeBytes(), freeBytes < threshold,
              store.lastWarning.map({ date.timeIntervalSince($0) >= Self.quietPeriod }) ?? true else { return }
        isChecking = true
        defer { isChecking = false }
        await refreshPermission()
        guard isPermitted,
              let overview = try? await service.overview(projectFolders: folderStore.folders) else { return }
        let cleanableBytes = CleanupSession.bytes(overview.plan.items)
        guard isEnabled, cleanableBytes >= Self.minimumCleanableBytes else { return }
        do {
            try await notifier.warn(freeBytes: freeBytes, cleanableBytes: cleanableBytes)
            store.lastWarning = date
        } catch {
            // Tried again at the next check.
        }
    }
}
