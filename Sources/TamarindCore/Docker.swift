public enum DockerResourceKind: String, Sendable, CaseIterable {
    case buildCache = "build cache"
    case unusedImages = "unused images"
    case stoppedContainers = "stopped containers"
    case volumes = "volumes"
}

public struct DockerResource: Sendable, Hashable {
    public let kind: DockerResourceKind
    public let itemIDs: Set<String>
    /// What Docker says would be released. An estimate, because items share layers.
    public let bytes: Int64

    public init(kind: DockerResourceKind, itemIDs: Set<String>, bytes: Int64) {
        self.kind = kind
        self.itemIDs = itemIDs
        self.bytes = bytes
    }
}

/// The Docker engine running on this Mac.
public protocol DockerEngine: Sendable {
    /// Empty when Docker is not installed. Throws when it is installed but does not answer.
    func resources() async throws -> [DockerResource]
    func remove(_ resource: DockerResource) async throws -> RemovalResult
}

/// Approves a resource only while it still consists of exactly the items the user saw.
public final class DockerSafetyPolicy: SafetyPolicy {
    private let engine: any DockerEngine

    public init(engine: any DockerEngine) {
        self.engine = engine
    }

    public func evaluate(_ target: CleanupTarget) async -> SafetyVerdict {
        guard target.risk != .high else { return .rejected(.riskNotAllowed(target.risk)) }
        guard target.method == .docker else { return .rejected(.methodNotAllowed) }
        guard case .docker(let resource) = target.location, resource.kind != .volumes else {
            return .rejected(.unknownLocation)
        }
        do {
            let current = try await engine.resources().first { $0.kind == resource.kind }
            return current?.itemIDs == resource.itemIDs ? .approved : .rejected(.changedSinceScan)
        } catch {
            return .rejected(.unreadable(String(describing: error)))
        }
    }
}
