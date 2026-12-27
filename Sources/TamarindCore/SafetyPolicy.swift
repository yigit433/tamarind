import Foundation

public enum RejectionReason: Sendable, Equatable {
    case riskNotAllowed(RiskLevel)
    case methodNotAllowed
    case unknownLocation
    case protectedLocation
    case symbolicLink
    case notADirectory
    case gitRepository
    case notAProject
    case trackedByGit
    case notIgnoredByGit
    case changedSinceScan
    case unreadable(String)
}

public enum SafetyVerdict: Sendable, Equatable {
    case approved
    case rejected(RejectionReason)
}

/// Decides whether a target may be cleaned. Anything uncertain must be rejected.
public protocol SafetyPolicy: Sendable {
    func evaluate(_ target: CleanupTarget) async -> SafetyVerdict
}

/// Sends every target to the policy for its category, which checks everything else on its own.
public final class RoutingSafetyPolicy: SafetyPolicy {
    private let caches: any SafetyPolicy
    private let projects: any SafetyPolicy
    private let docker: any SafetyPolicy

    public init(caches: any SafetyPolicy, projects: any SafetyPolicy, docker: any SafetyPolicy) {
        self.caches = caches
        self.projects = projects
        self.docker = docker
    }

    public func evaluate(_ target: CleanupTarget) async -> SafetyVerdict {
        switch target.category {
        case .packageCache, .buildCache, .developerTool, .userData: await caches.evaluate(target)
        case .projectOutput: await projects.evaluate(target)
        case .docker: await docker.evaluate(target)
        }
    }
}
