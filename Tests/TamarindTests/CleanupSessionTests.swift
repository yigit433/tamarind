import Foundation
import Testing
import TamarindApp
import TamarindCore
import TamarindSystem

@MainActor
struct CleanupSessionTests {
    private final class FolderStore: ProjectFolderStoring {
        var folders: [URL] = []
    }

    /// The real scan and plan of a temporary home, with recorded cleanups.
    private actor Service: CleanupServicing {
        let home: TemporaryHome
        private(set) var cleaned: [String] = []
        private(set) var scannedFolders: [[URL]] = []
        private let blocksCleanup: Bool

        init(home: TemporaryHome, blocksCleanup: Bool = false) {
            self.home = home
            self.blocksCleanup = blocksCleanup
        }

        func overview(projectFolders: [URL]) async throws -> CleanupOverview {
            scannedFolders.append(projectFolders)
            return try await LocalCleanupService(environment: .init(home: home.url, variables: [:]), path: nil)
                .overview(projectFolders: projectFolders)
        }

        func history() async throws -> [CleanupHistoryEntry] {
            try await LocalCleanupService(environment: .init(home: home.url, variables: [:]), path: nil).history()
        }

        func clean(_ id: String, in plan: CleanupPlan, projectFolders: [URL]) async -> CleanupResult? {
            cleaned.append(id)
            if blocksCleanup { try? await Task.sleep(for: .seconds(30)) }
            return await LocalCleanupService(environment: .init(home: home.url, variables: [:]), path: nil)
                .clean(id, in: plan, projectFolders: projectFolders)
        }
    }

    private let home: TemporaryHome

    init() throws {
        home = try TemporaryHome()
        try home.write("Library/Caches/pip/wheel", bytes: 50_000)
        try home.write("Library/Caches/CocoaPods/pod", bytes: 20_000)
    }

    private func session(_ service: Service, store: FolderStore = FolderStore()) -> CleanupSession {
        CleanupSession(service: service, folderStore: store, freeBytes: { 42 })
    }

    private func wait(_ session: CleanupSession, for phase: CleanupSession.Phase) async throws {
        for _ in 0..<500 where session.phase != phase { try await Task.sleep(for: .milliseconds(10)) }
        try #require(session.phase == phase)
    }

    @Test func scanSelectsDefaultsAndCleansOnlyTheSelection() async throws {
        let service = Service(home: home)
        let session = session(service)
        session.clean(["pip"])
        #expect(session.phase == .idle)

        session.scan()
        try await wait(session, for: .ready)
        #expect(session.selection == ["pip", "cocoapods"])

        session.setSelected(false, id: "cocoapods")
        session.setSelected(true, id: "not-in-plan")
        #expect(session.selection == ["pip"])
        session.clean(["cocoapods"])
        #expect(session.phase == .ready)
        session.clean(["pip", "cocoapods"])
        try await wait(session, for: .finished)
        #expect(session.cleaned.map(\.result.status) == [.cleaned])
        #expect(session.freedBytes >= 50_000 && session.trashedBytes == 0)
        #expect(!home.exists("Library/Caches/pip/wheel") && home.exists("Library/Caches/CocoaPods/pod"))
    }

    @Test func selectsSeveralItemsAtOnce() async throws {
        let session = session(Service(home: home))
        session.setSelected(true, ids: ["pip"])
        #expect(session.selection.isEmpty)
        session.scan()
        try await wait(session, for: .ready)
        session.setSelected(false, ids: ["pip", "cocoapods"])
        #expect(session.selection.isEmpty)
        session.setSelected(true, ids: ["pip", "not-in-plan"])
        #expect(session.selection == ["pip"])
    }

    @Test func cleaningLeavesSelectedItemsOfOtherPagesAlone() async throws {
        let session = session(Service(home: home))
        session.scan()
        try await wait(session, for: .ready)
        session.clean(["pip"])
        try await wait(session, for: .finished)
        #expect(!home.exists("Library/Caches/pip/wheel") && home.exists("Library/Caches/CocoaPods/pod"))
        #expect(session.history.map(\.name) == ["pip cache"])
        #expect(session.history.first?.outcome == .cleaned)
        #expect(session.history.first?.freedBytes == session.freedBytes)
    }

    @Test func historyShowsInterruptedCleanupsAndSkipsDamagedLines() throws {
        let history = FileCleanupHistory(url: home.historyURL)
        #expect(try history.records().isEmpty)
        func record(_ id: UUID, _ phase: CleanupRecord.Phase, _ outcome: CleanupOutcome?) -> CleanupRecord {
            CleanupRecord(
                id: id, date: Date(timeIntervalSince1970: 0), phase: phase, targetID: "t", name: "t", path: "/t",
                method: "m", outcome: outcome, freedBytes: outcome == nil ? nil : 5, message: nil)
        }
        let (first, second) = (UUID(), UUID())
        try history.append(record(first, .started, nil))
        try history.append(record(first, .finished, .cleaned))
        try history.append(record(second, .started, nil))
        let handle = try FileHandle(forWritingTo: home.historyURL)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"id\":".utf8))
        try handle.close()
        let entries = CleanupHistoryEntry.entries(from: try history.records())
        #expect(entries.map(\.id) == [second, first])
        #expect(entries.map(\.outcome) == [nil, .cleaned])
        #expect(entries.map(\.freedBytes) == [0, 5])
    }

    @Test func changingFoldersIsSavedAndRescans() async throws {
        let store = FolderStore()
        let service = Service(home: home)
        let session = session(service, store: store)
        let folder = home.url.appending(path: "code", directoryHint: .isDirectory).standardizedFileURL
        session.addProjectFolders([folder])
        session.addProjectFolders([folder])
        try await wait(session, for: .ready)
        #expect(store.folders == [folder])
        #expect(await service.scannedFolders == [[folder]])
        session.removeProjectFolder(folder)
        try await wait(session, for: .ready)
        #expect(store.folders.isEmpty)
    }

    @Test func stoppingACleanupLeavesTheRestAlone() async throws {
        let service = Service(home: home, blocksCleanup: true)
        let session = session(service)
        session.scan()
        try await wait(session, for: .ready)
        session.clean(session.selection)
        while await service.cleaned.isEmpty { await Task.yield() }
        session.scan()
        #expect(session.isCleaning)
        session.stop()
        try await wait(session, for: .finished)
        #expect(await service.cleaned.count == 1)
        #expect(session.cleaned.map(\.result.status) == [.cancelled])
        #expect(home.exists("Library/Caches/pip/wheel") && home.exists("Library/Caches/CocoaPods/pod"))
    }

    @Test func stoppingAScanReturnsToIdle() async throws {
        let session = session(Service(home: home))
        session.scan()
        session.stop()
        try await Task.sleep(for: .milliseconds(200))
        #expect(session.phase == .idle && session.overview == nil)
    }
}
