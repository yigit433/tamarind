import Foundation
import TamarindCore

/// pip, uv and Hugging Face.
public final class PythonCleaner: CleanupProvider {
    public let id = "python"
    private let environment: ToolEnvironment

    public init(environment: ToolEnvironment) {
        self.environment = environment
    }

    public func targets() -> [CleanupTarget] {
        let uvCache = environment.directory("UV_CACHE_DIR", default: ".cache/uv")
        return [
            CleanupTarget(
                id: "pip",
                name: "pip cache",
                url: environment.directory("PIP_CACHE_DIR", default: "Library/Caches/pip"),
                category: .packageCache,
                risk: .low,
                processNames: ["pip", "pip3"]
            ),
            CleanupTarget(
                id: "uv",
                name: "uv cache",
                url: uvCache,
                category: .packageCache,
                risk: .low,
                method: .command(ToolCommand(
                    tool: "uv",
                    arguments: ["cache", "clean", "--no-config"],
                    environment: ["UV_CACHE_DIR": uvCache.path(percentEncoded: false)]
                )),
                processNames: ["uv", "uvx"]
            ),
            CleanupTarget(
                id: "huggingface",
                name: "Hugging Face models",
                url: environment.directory("HF_HOME", default: ".cache/huggingface"),
                category: .userData,
                risk: .high
            ),
        ]
    }
}
