/// An approved target together with the state it was approved in.
public struct PlannedCleanup: Sendable, Equatable {
    public let target: CleanupTarget
    public let usage: DiskUsage
    /// `nil` for targets that are not directories.
    public let identity: FileIdentity?
    /// How the target will be cleaned on this Mac.
    public let method: CleanupMethod
    /// Running processes that use the target.
    public let inUseBy: Set<String>

    /// The project changed within the planner's activity window.
    public let isRecentlyActive: Bool
    /// The project has not changed for longer than the planner's forgotten age.
    public let isForgotten: Bool

    public var isSelectedByDefault: Bool {
        inUseBy.isEmpty && !isRecentlyActive && !target.requiresExplicitChoice
    }
}

public struct RejectedCleanup: Sendable, Equatable {
    public let target: CleanupTarget
    public let usage: DiskUsage
    public let reason: RejectionReason
}

/// What may be cleaned. Only `CleanupPlanner` can create one, and only a plan can be executed.
public struct CleanupPlan: Sendable, Equatable {
    public let items: [PlannedCleanup]
    public let rejected: [RejectedCleanup]

    init(items: [PlannedCleanup], rejected: [RejectedCleanup]) {
        self.items = items
        self.rejected = rejected
    }

    public var defaultSelection: Set<CleanupTarget.ID> {
        Set(items.lazy.filter(\.isSelectedByDefault).map(\.target.id))
    }
}
