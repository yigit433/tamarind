import Foundation
import TamarindCore

/// Go.
public final class GoCleaner: CleanupProvider {
    public let id = "go"
    private let environment: ToolEnvironment

    public init(environment: ToolEnvironment) {
        self.environment = environment
    }

    public func targets() -> [CleanupTarget] {
        let buildCache = environment.directory("GOCACHE", default: "Library/Caches/go-build")
        let moduleCache = environment.directory("GOMODCACHE", default: "go/pkg/mod")
        return [
            CleanupTarget(
                id: "go-build",
                name: "Go build cache",
                url: buildCache,
                category: .buildCache,
                risk: .low,
                method: goCommand("-cache", "GOCACHE", buildCache),
                processNames: ["go", "gopls"]
            ),
            CleanupTarget(
                id: "go-mod",
                name: "Go module cache",
                url: moduleCache,
                category: .packageCache,
                risk: .low,
                method: goCommand("-modcache", "GOMODCACHE", moduleCache),
                processNames: ["go", "gopls"]
            ),
        ]
    }

    private func goCommand(_ flag: String, _ variable: String, _ location: URL) -> CleanupMethod {
        .command(ToolCommand(
            tool: "go",
            arguments: ["clean", flag],
            environment: [variable: location.path(percentEncoded: false), "GOTOOLCHAIN": "local"]
        ))
    }
}
