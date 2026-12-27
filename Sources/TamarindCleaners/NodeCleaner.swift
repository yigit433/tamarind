import Foundation
import TamarindCore

/// npm, pnpm, Yarn, Bun and Playwright.
public final class NodeCleaner: CleanupProvider {
    public let id = "node"
    private let environment: ToolEnvironment

    public init(environment: ToolEnvironment) {
        self.environment = environment
    }

    public func targets() -> [CleanupTarget] {
        [
            CleanupTarget(
                id: "npm",
                name: "npm cache",
                url: environment.directory("npm_config_cache", default: ".npm").appending(path: "_cacache", directoryHint: .isDirectory),
                category: .packageCache,
                risk: .low,
                processNames: ["node", "npm"]
            ),
            CleanupTarget(
                id: "pnpm",
                name: "pnpm store",
                url: environment.directory(default: "Library/pnpm/store"),
                category: .packageCache,
                risk: .medium // projects may link into the store
            ),
            CleanupTarget(
                id: "yarn-classic",
                name: "Yarn Classic cache",
                url: environment.directory("YARN_CACHE_FOLDER", default: "Library/Caches/Yarn"),
                category: .packageCache,
                risk: .low,
                processNames: ["node", "yarn"]
            ),
            CleanupTarget(
                id: "yarn-berry",
                name: "Yarn Berry cache",
                url: environment.directory(default: ".yarn/berry/cache"),
                category: .packageCache,
                risk: .medium // Plug'n'Play projects run straight from this cache
            ),
            CleanupTarget(
                id: "bun",
                name: "Bun cache",
                url: environment.directory("BUN_INSTALL_CACHE_DIR", default: ".bun/install/cache"),
                category: .packageCache,
                risk: .low,
                processNames: ["bun"]
            ),
            CleanupTarget(
                id: "playwright",
                name: "Playwright browsers",
                url: environment.directory("PLAYWRIGHT_BROWSERS_PATH", default: "Library/Caches/ms-playwright"),
                category: .developerTool,
                risk: .medium
            ),
        ]
    }
}
