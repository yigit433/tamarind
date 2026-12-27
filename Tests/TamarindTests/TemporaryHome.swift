import Foundation
import TamarindCleaners
import TamarindCore
import TamarindSystem

/// A throwaway home directory. Tests that delete anything must work inside one.
final class TemporaryHome: Sendable {
    let url = FileManager.default.temporaryDirectory
        .appending(path: "tamarind-home-\(UUID().uuidString)", directoryHint: .isDirectory)
    let fileSystem = LocalFileSystem()

    init() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        chmodRecursively()
        try? FileManager.default.removeItem(at: url)
    }

    private func chmodRecursively() {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/chmod")
        process.arguments = ["-R", "u+rwX", url.path(percentEncoded: false)]
        try? process.run()
        process.waitUntilExit()
    }

    @discardableResult
    func write(_ path: String, bytes: Int = 10_000) throws -> URL {
        let file = url.appending(path: path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 7, count: bytes).write(to: file)
        return file
    }

    func link(_ path: String, to destination: URL) throws {
        let link = url.appending(path: path)
        try FileManager.default.createDirectory(
            at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: destination)
    }

    func exists(_ path: String) -> Bool {
        (try? fileSystem.kind(at: url.appending(path: path))) != nil
    }

    var historyURL: URL { FileCleanupHistory.defaultURL(home: url) }

    func git(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/git")
        process.arguments = ["-C", url.path] + arguments
        process.environment = ["HOME": url.path, "PATH": "/usr/bin:/bin"]
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.executableLoad) }
    }

    func cachePolicy() async throws -> CacheSafetyPolicy {
        CacheSafetyPolicy(
            home: url,
            allowedLocations: try await CleanerCatalog.defaultLocations(home: url),
            fileSystem: fileSystem
        )
    }

    func policy(roots: [URL], docker: any DockerEngine) async throws -> RoutingSafetyPolicy {
        RoutingSafetyPolicy(
            caches: try await cachePolicy(),
            projects: ProjectSafetyPolicy(
                home: url, roots: roots, artifacts: ProjectCleaner.artifacts,
                fileSystem: fileSystem, git: LocalGit(home: url)),
            docker: DockerSafetyPolicy(engine: docker)
        )
    }

    func plan(
        variables: [String: String] = [:], running: Set<String> = [], searchPaths: [String] = [],
        roots: [URL] = [], docker: any DockerEngine = StubDocker()
    ) async throws -> CleanupPlan {
        let environment = ToolEnvironment(home: url, variables: variables)
        let providers = CleanerCatalog.all(environment: environment) + [DockerCleaner(engine: docker)]
            + roots.map { ProjectCleaner(root: $0, home: url, fileSystem: fileSystem) }
        let report = try await CleanupScanner(providers: providers, fileSystem: fileSystem).scan()
        return await CleanupPlanner(
            policy: try await policy(roots: roots, docker: docker),
            fileSystem: fileSystem,
            processes: StubProcesses(names: running),
            commandRunner: LocalCommandRunner(home: url, searchPaths: searchPaths)
        ).makePlan(from: report)
    }

    func executor(
        searchPaths: [String] = [], history: (any CleanupHistory)? = nil,
        roots: [URL] = [], docker: any DockerEngine = StubDocker()
    ) async throws -> CleanupExecutor {
        CleanupExecutor(
            policy: try await policy(roots: roots, docker: docker),
            fileSystem: fileSystem,
            directoryCleaner: LocalDirectoryCleaner(),
            trash: FolderTrash(folder: url.appending(path: "Trash")),
            commandRunner: LocalCommandRunner(home: url, searchPaths: searchPaths),
            docker: docker,
            history: history ?? FileCleanupHistory(url: historyURL)
        )
    }
}

struct StubProcesses: ProcessListing {
    let names: Set<String>
    func runningProcessNames() -> Set<String> { names }
}

/// Stands in for the user's Trash.
struct FolderTrash: Trashing {
    let folder: URL
    func moveToTrash(_ url: URL, matching identity: FileIdentity) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appending(path: url.lastPathComponent)
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
    }
}

/// Stands in for the user's Docker.
final class StubDocker: DockerEngine, @unchecked Sendable {
    private let lock = NSLock()
    private var current: [DockerResource]
    private var removedKinds: [DockerResourceKind] = []

    init(_ resources: [DockerResource] = []) { current = resources }

    var removed: [DockerResourceKind] { lock.withLock { removedKinds } }
    func replace(with resources: [DockerResource]) { lock.withLock { current = resources } }
    func resources() -> [DockerResource] { lock.withLock { current } }
    func remove(_ resource: DockerResource) -> RemovalResult {
        lock.withLock { removedKinds.append(resource.kind) }
        return RemovalResult(freedBytes: resource.bytes)
    }
}
