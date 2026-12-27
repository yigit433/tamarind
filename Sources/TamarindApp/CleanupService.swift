import Foundation
import TamarindCleaners
import TamarindCore
import TamarindSystem

public struct CleanupOverview: Sendable, Equatable {
    public let report: ScanReport
    public let plan: CleanupPlan

    public init(report: ScanReport, plan: CleanupPlan) {
        self.report = report
        self.plan = plan
    }
}

public protocol CleanupServicing: Sendable {
    /// Scans and plans. Deletes nothing.
    func overview(projectFolders: [URL]) async throws -> CleanupOverview
    /// Cleans one item of the plan.
    func clean(_ id: CleanupTarget.ID, in plan: CleanupPlan, projectFolders: [URL]) async -> CleanupResult?
    /// Past cleanups, newest first.
    func history() async throws -> [CleanupHistoryEntry]
}

/// Wires the scanner, the safety policies and the executor to this Mac.
public final class LocalCleanupService: CleanupServicing {
    private let environment: ToolEnvironment
    private let fileSystem = LocalFileSystem()
    private let docker: LocalDockerEngine
    private let commandRunner: LocalCommandRunner
    private let history: FileCleanupHistory

    public init(environment: ToolEnvironment, path: String?) {
        let home = environment.home
        self.environment = environment
        self.docker = LocalDockerEngine(sockets: LocalDockerEngine.defaultSockets(home: home))
        self.commandRunner = LocalCommandRunner(
            home: home, searchPaths: LocalCommandRunner.defaultSearchPaths(home: home, path: path))
        self.history = FileCleanupHistory(url: FileCleanupHistory.defaultURL(home: home))
    }

    public func overview(projectFolders: [URL]) async throws -> CleanupOverview {
        let providers = CleanerCatalog.all(environment: environment) + [DockerCleaner(engine: docker)]
            + projectFolders.map { ProjectCleaner(root: $0, home: environment.home, fileSystem: fileSystem) }
        let report = try await CleanupScanner(providers: providers, fileSystem: fileSystem).scan()
        let planner = CleanupPlanner(
            policy: try await policy(projectFolders: projectFolders),
            fileSystem: fileSystem,
            processes: LocalProcessList(),
            commandRunner: commandRunner
        )
        let plan = await planner.makePlan(from: report)
        try Task.checkCancellation()
        return CleanupOverview(report: report, plan: plan)
    }

    public func clean(
        _ id: CleanupTarget.ID, in plan: CleanupPlan, projectFolders: [URL]
    ) async -> CleanupResult? {
        guard let policy = try? await policy(projectFolders: projectFolders) else { return nil }
        let executor = CleanupExecutor(
            policy: policy,
            fileSystem: fileSystem,
            directoryCleaner: LocalDirectoryCleaner(),
            trash: LocalTrash(),
            commandRunner: commandRunner,
            docker: docker,
            history: history
        )
        return await executor.execute(plan, selection: [id]).first
    }

    public func history() async throws -> [CleanupHistoryEntry] {
        CleanupHistoryEntry.entries(from: try history.records())
    }

    private func policy(projectFolders: [URL]) async throws -> any SafetyPolicy {
        let home = environment.home
        return RoutingSafetyPolicy(
            caches: CacheSafetyPolicy(
                home: home,
                allowedLocations: try await CleanerCatalog.defaultLocations(home: home),
                fileSystem: fileSystem
            ),
            projects: ProjectSafetyPolicy(
                home: home, roots: projectFolders, artifacts: ProjectCleaner.artifacts,
                fileSystem: fileSystem, git: LocalGit(home: home)
            ),
            docker: DockerSafetyPolicy(engine: docker)
        )
    }
}
