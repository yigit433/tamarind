import Foundation

public protocol ProcessListing: Sendable {
    func runningProcessNames() -> Set<String>
}

/// Turns a scan into a plan. Deletes nothing.
public final class CleanupPlanner: Sendable {
    private let policy: any SafetyPolicy
    private let fileSystem: any FileSystem
    private let processes: any ProcessListing
    private let commandRunner: any CommandRunning
    private let activityWindow: TimeInterval
    private let forgottenAge: TimeInterval

    public init(
        policy: any SafetyPolicy,
        fileSystem: any FileSystem,
        processes: any ProcessListing,
        commandRunner: any CommandRunning,
        activityWindow: TimeInterval = 14 * 24 * 60 * 60,
        forgottenAge: TimeInterval = 90 * 24 * 60 * 60
    ) {
        self.policy = policy
        self.fileSystem = fileSystem
        self.processes = processes
        self.commandRunner = commandRunner
        self.activityWindow = activityWindow
        self.forgottenAge = forgottenAge
    }

    public func makePlan(from report: ScanReport) async -> CleanupPlan {
        let activeSince = Date(timeIntervalSinceNow: -activityWindow)
        let forgottenBefore = Date(timeIntervalSinceNow: -forgottenAge)
        let running = processes.runningProcessNames()
        var items: [PlannedCleanup] = []
        var rejected: [RejectedCleanup] = []

        for item in report.items {
            if case .rejected(let reason) = await policy.evaluate(item.target) {
                rejected.append(RejectedCleanup(target: item.target, usage: item.usage, reason: reason))
                continue
            }
            do {
                items.append(PlannedCleanup(
                    target: item.target,
                    usage: item.usage,
                    identity: try item.target.url.map(fileSystem.identity),
                    method: effectiveMethod(for: item.target),
                    inUseBy: item.target.processNames.intersection(running),
                    isRecentlyActive: item.target.lastActivity.map { $0 > activeSince } ?? false,
                    isForgotten: item.target.lastActivity.map { $0 < forgottenBefore } ?? false
                ))
            } catch {
                let reason = RejectionReason.unreadable(String(describing: error))
                rejected.append(RejectedCleanup(target: item.target, usage: item.usage, reason: reason))
            }
        }
        return CleanupPlan(items: items, rejected: rejected)
    }

    /// A cache can outlive its tool. Without the tool, the directory is emptied directly.
    private func effectiveMethod(for target: CleanupTarget) -> CleanupMethod {
        if case .command(let command) = target.method, !commandRunner.isInstalled(command.tool) {
            return .removeContents
        }
        return target.method
    }
}
