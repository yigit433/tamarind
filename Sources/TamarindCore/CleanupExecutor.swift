import Foundation

public struct RemovalResult: Sendable, Equatable {
    public let freedBytes: Int64
    public let failedEntries: Int
    public let firstFailure: String?
    public let wasCancelled: Bool

    public init(freedBytes: Int64, failedEntries: Int = 0, firstFailure: String? = nil, wasCancelled: Bool = false) {
        self.freedBytes = freedBytes
        self.failedEntries = failedEntries
        self.firstFailure = firstFailure
        self.wasCancelled = wasCancelled
    }
}

public protocol DirectoryCleaning: Sendable {
    /// Empties the directory only if it is still the one described by `identity`.
    func removeContents(of url: URL, matching identity: FileIdentity) throws -> RemovalResult
}

public protocol Trashing: Sendable {
    /// Moves the directory to the Trash only if it is still the one described by `identity`.
    /// Returns where it went.
    func moveToTrash(_ url: URL, matching identity: FileIdentity) throws -> URL
}

public struct CommandResult: Sendable, Equatable {
    public let exitCode: Int32
    public let errorOutput: String

    public init(exitCode: Int32, errorOutput: String) {
        self.exitCode = exitCode
        self.errorOutput = errorOutput
    }
}

public protocol CommandRunning: Sendable {
    func isInstalled(_ tool: String) -> Bool
    func run(_ command: ToolCommand) async throws -> CommandResult
}

public struct CleanupResult: Sendable, Equatable {
    public enum Status: Sendable, Equatable {
        case cleaned
        /// Can be restored from the given place. No space is freed until the Trash is emptied.
        case movedToTrash(URL)
        /// Something was cleaned, but not everything.
        case partial(String)
        /// Nothing was touched.
        case skipped(RejectionReason)
        case cancelled
        case failed(String)
    }

    public let targetID: CleanupTarget.ID
    public let status: Status
    public let freedBytes: Int64
}

/// The only entry point for deleting anything.
public final class CleanupExecutor: Sendable {
    private let policy: any SafetyPolicy
    private let fileSystem: any FileSystem
    private let directoryCleaner: any DirectoryCleaning
    private let trash: any Trashing
    private let commandRunner: any CommandRunning
    private let docker: any DockerEngine
    private let history: any CleanupHistory

    public init(
        policy: any SafetyPolicy,
        fileSystem: any FileSystem,
        directoryCleaner: any DirectoryCleaning,
        trash: any Trashing,
        commandRunner: any CommandRunning,
        docker: any DockerEngine,
        history: any CleanupHistory
    ) {
        self.policy = policy
        self.fileSystem = fileSystem
        self.directoryCleaner = directoryCleaner
        self.trash = trash
        self.commandRunner = commandRunner
        self.docker = docker
        self.history = history
    }

    /// Cleans the selected plan items one by one. Every item is checked again right before it is touched.
    public func execute(_ plan: CleanupPlan, selection: Set<CleanupTarget.ID>) async -> [CleanupResult] {
        var results: [CleanupResult] = []
        for item in plan.items where selection.contains(item.target.id) {
            results.append(await clean(item))
        }
        return results
    }

    private func clean(_ item: PlannedCleanup) async -> CleanupResult {
        let target = item.target
        if Task.isCancelled {
            return CleanupResult(targetID: target.id, status: .cancelled, freedBytes: 0)
        }
        if let reason = await rejection(of: item) {
            return CleanupResult(targetID: target.id, status: .skipped(reason), freedBytes: 0)
        }

        let recordID = UUID()
        do {
            try record(recordID, .started, target, item.method)
        } catch {
            // Without a history entry nothing is deleted.
            let message = "History is not writable: \(error)"
            return CleanupResult(targetID: target.id, status: .failed(message), freedBytes: 0)
        }

        let (status, freedBytes) = await perform(item)

        do {
            try record(recordID, .finished, target, item.method, status: status, freedBytes: freedBytes)
        } catch {
            let message = "Cleanup ran, but its result could not be saved: \(error)"
            return CleanupResult(targetID: target.id, status: .partial(message), freedBytes: freedBytes)
        }
        return CleanupResult(targetID: target.id, status: status, freedBytes: freedBytes)
    }

    private func rejection(of item: PlannedCleanup) async -> RejectionReason? {
        if case .rejected(let reason) = await policy.evaluate(item.target) { return reason }
        guard let url = item.target.url else { return nil }
        do {
            return try fileSystem.identity(of: url) == item.identity ? nil : .changedSinceScan
        } catch {
            return .unreadable(String(describing: error))
        }
    }

    private func perform(_ item: PlannedCleanup) async -> (CleanupResult.Status, Int64) {
        do {
            switch (item.method, item.target.location, item.identity) {
            case (.removeContents, .directory(let url), let identity?):
                let result = try directoryCleaner.removeContents(of: url, matching: identity)
                if result.wasCancelled { return (.partial("Cancelled"), result.freedBytes) }
                if let failure = result.firstFailure {
                    return (.partial("\(result.failedEntries) not removed: \(failure)"), result.freedBytes)
                }
                return (.cleaned, result.freedBytes)

            case (.moveToTrash, .directory(let url), let identity?):
                return (.movedToTrash(try trash.moveToTrash(url, matching: identity)), 0)

            case (.command(let command), .directory(let url), _):
                let before = try fileSystem.diskUsage(of: url).allocatedBytes
                let result = try await commandRunner.run(command)
                // The command may already have deleted something, so measure even when it failed.
                let freed = max(0, before - remainingBytes(at: url, fallback: before))
                guard result.exitCode == 0 else {
                    let message = "\(command.tool) exited with \(result.exitCode): \(result.errorOutput)"
                    return (freed > 0 ? .partial(message) : .failed(message), freed)
                }
                return (.cleaned, freed)

            case (.docker, .docker(let resource), _):
                let result = try await docker.remove(resource)
                if let failure = result.firstFailure {
                    let message = "\(result.failedEntries) not removed: \(failure)"
                    let removedNothing = result.failedEntries == resource.itemIDs.count
                    return (removedNothing ? .failed(message) : .partial(message), result.freedBytes)
                }
                return (.cleaned, result.freedBytes)

            default:
                return (.failed("The cleanup method does not fit the target"), 0)
            }
        } catch {
            return (.failed(String(describing: error)), 0)
        }
    }

    private func remainingBytes(at url: URL, fallback: Int64) -> Int64 {
        do {
            guard try fileSystem.kind(at: url) != nil else { return 0 }
            return try fileSystem.diskUsage(of: url).allocatedBytes
        } catch {
            return fallback
        }
    }

    private func record(
        _ id: UUID, _ phase: CleanupRecord.Phase, _ target: CleanupTarget, _ method: CleanupMethod,
        status: CleanupResult.Status? = nil, freedBytes: Int64? = nil
    ) throws {
        try history.append(CleanupRecord(
            id: id,
            date: Date(),
            phase: phase,
            targetID: target.id,
            name: target.name,
            path: target.location.description,
            method: method.summary,
            outcome: status.map(Self.outcome),
            freedBytes: freedBytes,
            message: status.flatMap(Self.message)
        ))
    }

    private static func outcome(of status: CleanupResult.Status) -> CleanupOutcome {
        switch status {
        case .cleaned: .cleaned
        case .movedToTrash: .movedToTrash
        case .partial: .partial
        case .failed, .skipped, .cancelled: .failed
        }
    }

    private static func message(for status: CleanupResult.Status) -> String? {
        switch status {
        case .cleaned: nil
        case .movedToTrash(let url): "Moved to \(url.path(percentEncoded: false))"
        case .partial(let message), .failed(let message): message
        case .cancelled: "Cancelled"
        case .skipped(let reason): String(describing: reason)
        }
    }
}
