import TamarindCore

public final class DockerCleaner: CleanupProvider {
    public let id = "docker"
    private let engine: any DockerEngine

    public init(engine: any DockerEngine) {
        self.engine = engine
    }

    public func targets() async throws -> [CleanupTarget] {
        try await engine.resources().filter { !$0.itemIDs.isEmpty }.map { resource in
            CleanupTarget(
                id: "docker:\(resource.kind.rawValue)",
                name: "Docker \(resource.kind.rawValue)",
                location: .docker(resource),
                category: .docker,
                risk: resource.kind == .volumes ? .high : .medium,
                method: .docker,
                // Images may exist only here, and containers may hold data written inside them.
                requiresExplicitChoice: resource.kind != .buildCache
            )
        }
    }
}
