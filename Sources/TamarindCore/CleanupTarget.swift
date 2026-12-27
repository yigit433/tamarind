import Foundation

public enum RiskLevel: String, Sendable, CaseIterable {
    /// Recreated automatically by the owning tool.
    case low
    /// Recoverable, but costs time or a manual step.
    case medium
    /// May hold data that cannot be recreated; shown only.
    case high
}

public enum CleanupCategory: String, Sendable, CaseIterable {
    case packageCache
    case buildCache
    case developerTool
    case projectOutput
    case docker
    case userData
}

public enum CleanupLocation: Sendable, Hashable, CustomStringConvertible {
    case directory(URL)
    case docker(DockerResource)

    public var description: String {
        switch self {
        case .directory(let url): url.path(percentEncoded: false)
        case .docker(let resource): "docker: \(resource.kind.rawValue) (\(resource.itemIDs.count))"
        }
    }
}

/// A location that may be worth cleaning. It describes the location and grants no right to delete it.
public struct CleanupTarget: Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let location: CleanupLocation
    public let category: CleanupCategory
    public let risk: RiskLevel
    public let method: CleanupMethod
    /// Processes that use this location. While one runs, the target is not selected by default.
    public let processNames: Set<String>
    /// Last change in the project the target belongs to. Recent projects are not selected by default.
    public let lastActivity: Date?
    /// Never selected by default, because the user has to weigh the loss.
    public let requiresExplicitChoice: Bool

    public init(
        id: String,
        name: String,
        location: CleanupLocation,
        category: CleanupCategory,
        risk: RiskLevel,
        method: CleanupMethod = .removeContents,
        processNames: Set<String> = [],
        lastActivity: Date? = nil,
        requiresExplicitChoice: Bool = false
    ) {
        self.id = id
        self.name = name
        self.location = location
        self.category = category
        self.risk = risk
        self.method = method
        self.processNames = processNames
        self.lastActivity = lastActivity
        self.requiresExplicitChoice = requiresExplicitChoice
    }

    public init(
        id: String,
        name: String,
        url: URL,
        category: CleanupCategory,
        risk: RiskLevel,
        method: CleanupMethod = .removeContents,
        processNames: Set<String> = [],
        lastActivity: Date? = nil
    ) {
        self.init(
            id: id, name: name, location: .directory(url), category: category, risk: risk,
            method: method, processNames: processNames, lastActivity: lastActivity
        )
    }

    public var url: URL? {
        if case .directory(let url) = location { url } else { nil }
    }
}
