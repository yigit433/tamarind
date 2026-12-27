import Foundation
import TamarindCore

/// Cargo and rustup.
public final class RustCleaner: CleanupProvider {
    public let id = "rust"
    private let environment: ToolEnvironment

    public init(environment: ToolEnvironment) {
        self.environment = environment
    }

    public func targets() -> [CleanupTarget] {
        let cargo = environment.directory("CARGO_HOME", default: ".cargo")
        return [
            CleanupTarget(
                id: "cargo-registry",
                name: "Cargo registry",
                url: cargo.appending(path: "registry", directoryHint: .isDirectory),
                category: .packageCache,
                risk: .low,
                processNames: ["cargo", "rustc", "rust-analyzer"]
            ),
            CleanupTarget(
                id: "cargo-git",
                name: "Cargo git dependencies",
                url: cargo.appending(path: "git", directoryHint: .isDirectory),
                category: .packageCache,
                risk: .low,
                processNames: ["cargo", "rustc", "rust-analyzer"]
            ),
            CleanupTarget(
                id: "rustup-toolchains",
                name: "Rust toolchains",
                url: environment.directory("RUSTUP_HOME", default: ".rustup").appending(path: "toolchains", directoryHint: .isDirectory),
                category: .developerTool,
                risk: .medium
            ),
        ]
    }
}
