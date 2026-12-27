import Foundation
import Observation
import TamarindCore

/// State behind the menu bar panel and the cleanup window.
@MainActor
@Observable
public final class CleanupSession {
    public enum Phase: Equatable {
        case idle
        case scanning
        case ready
        case cleaning(completed: Int, total: Int)
        case finished
    }

    public struct CleanedItem: Identifiable, Equatable {
        public let item: PlannedCleanup
        public let result: CleanupResult
        public var id: CleanupTarget.ID { item.target.id }
    }

    public private(set) var phase = Phase.idle
    public private(set) var overview: CleanupOverview?
    public private(set) var selection: Set<CleanupTarget.ID> = []
    public private(set) var cleaned: [CleanedItem] = []
    public private(set) var projectFolders: [URL]
    public private(set) var freeBytes: Int64?
    public private(set) var history: [CleanupHistoryEntry] = []

    private let service: any CleanupServicing
    private let folderStore: any ProjectFolderStoring
    private let readFreeBytes: () -> Int64?
    private var task: Task<Void, Never>?

    public init(
        service: any CleanupServicing,
        folderStore: any ProjectFolderStoring,
        freeBytes: @escaping () -> Int64?
    ) {
        self.service = service
        self.folderStore = folderStore
        self.readFreeBytes = freeBytes
        self.projectFolders = folderStore.folders
        self.freeBytes = freeBytes()
    }

    // MARK: Derived state

    public var items: [PlannedCleanup] { overview?.plan.items ?? [] }
    public var cleanableBytes: Int64 { Self.bytes(items) }
    public var freedBytes: Int64 { cleaned.reduce(0) { $0 + $1.result.freedBytes } }

    /// Size of what went to the Trash and still occupies the disk.
    public var trashedBytes: Int64 {
        Self.bytes(cleaned.filter { if case .movedToTrash = $0.result.status { true } else { false } }.map(\.item))
    }

    public var isCleaning: Bool {
        if case .cleaning = phase { true } else { false }
    }

    public static func bytes(_ items: [PlannedCleanup]) -> Int64 {
        items.reduce(0) { $0 + $1.usage.allocatedBytes }
    }

    // MARK: Actions

    public func scan() {
        guard !isCleaning else { return }
        task?.cancel()
        phase = .scanning
        overview = nil
        selection = []
        cleaned = []
        let folders = projectFolders
        task = Task {
            let overview = try? await service.overview(projectFolders: folders)
            // A newer scan or a stop has already moved the session on.
            guard !Task.isCancelled else { return }
            self.overview = overview
            selection = overview?.plan.defaultSelection ?? []
            freeBytes = readFreeBytes()
            phase = overview == nil ? .idle : .ready
        }
    }

    public func setSelected(_ isSelected: Bool, id: CleanupTarget.ID) {
        setSelected(isSelected, ids: [id])
    }

    public func setSelected(_ isSelected: Bool, ids: Set<CleanupTarget.ID>) {
        guard phase == .ready else { return }
        let known = ids.intersection(items.map(\.target.id))
        if isSelected { selection.formUnion(known) } else { selection.subtract(known) }
    }

    /// Cleans exactly the given items, which must be selected. The caller must have shown them and asked first.
    public func clean(_ ids: Set<CleanupTarget.ID>) {
        let items = items.filter { ids.contains($0.target.id) && selection.contains($0.target.id) }
        guard phase == .ready, let plan = overview?.plan, !items.isEmpty else { return }
        let folders = projectFolders
        phase = .cleaning(completed: 0, total: items.count)
        task = Task {
            for item in items {
                if Task.isCancelled { break }
                if let result = await service.clean(item.target.id, in: plan, projectFolders: folders) {
                    cleaned.append(CleanedItem(item: item, result: result))
                }
                phase = .cleaning(completed: cleaned.count, total: items.count)
            }
            freeBytes = readFreeBytes()
            await loadHistory()
            phase = .finished
        }
    }

    public func loadHistory() async {
        if let entries = try? await service.history() { history = entries }
    }

    /// Stops and waits until nothing is being deleted anymore.
    public func finishBeforeQuitting() async {
        stop()
        await task?.value
    }

    /// Ends a scan at once and a cleanup after the file being removed.
    public func stop() {
        task?.cancel()
        if phase == .scanning { phase = .idle }
    }

    public func addProjectFolders(_ urls: [URL]) {
        updateFolders(projectFolders + urls.map(\.standardizedFileURL).filter { !projectFolders.contains($0) })
    }

    public func removeProjectFolder(_ url: URL) {
        updateFolders(projectFolders.filter { $0 != url })
    }

    /// The current plan was made for the old folders, so changing them starts over.
    private func updateFolders(_ folders: [URL]) {
        guard !isCleaning, folders != projectFolders else { return }
        projectFolders = folders
        folderStore.folders = folders
        scan()
    }
}
