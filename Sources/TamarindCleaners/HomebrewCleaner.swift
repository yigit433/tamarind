import Foundation
import TamarindCore

/// Homebrew.
public final class HomebrewCleaner: CleanupProvider {
    public let id = "homebrew"
    private let environment: ToolEnvironment

    public init(environment: ToolEnvironment) {
        self.environment = environment
    }

    public func targets() -> [CleanupTarget] {
        [
            CleanupTarget(
                id: "homebrew",
                name: "Homebrew downloads",
                url: environment.directory("HOMEBREW_CACHE", default: "Library/Caches/Homebrew"),
                category: .packageCache,
                risk: .low,
                processNames: ["brew", "ruby"]
            ),
        ]
    }
}
