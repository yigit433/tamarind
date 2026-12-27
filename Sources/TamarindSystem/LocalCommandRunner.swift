import Foundation
import TamarindCore

public struct ToolNotFound: Error, Equatable, CustomStringConvertible {
    public let tool: String
    public var description: String { "\(tool) is not installed" }
}

/// Runs developer tools with a minimal environment.
public final class LocalCommandRunner: CommandRunning {
    private let home: URL
    private let searchPaths: [String]
    private let timeout: TimeInterval

    public init(home: URL, searchPaths: [String], timeout: TimeInterval = 600) {
        self.home = home
        self.searchPaths = searchPaths.filter { $0.hasPrefix("/") }
        self.timeout = timeout
    }

    /// `PATH` plus the usual install locations, because GUI apps start with a bare `PATH`.
    public static func defaultSearchPaths(home: URL, path: String?) -> [String] {
        let home = home.path(percentEncoded: false)
        let userPaths = [".local/bin", ".cargo/bin", "go/bin"].map { (home.hasSuffix("/") ? home : home + "/") + $0 }
        return (path ?? "").split(separator: ":").map(String.init)
            + ["/opt/homebrew/bin", "/usr/local/bin", "/usr/local/go/bin"] + userPaths + ["/usr/bin", "/bin"]
    }

    public func isInstalled(_ tool: String) -> Bool {
        executablePath(of: tool) != nil
    }

    private func executablePath(of tool: String) -> String? {
        searchPaths.lazy.map { "\($0)/\(tool)" }.first(where: FileManager.default.isExecutableFile(atPath:))
    }

    public func run(_ command: ToolCommand) async throws -> CommandResult {
        guard let executable = executablePath(of: command.tool) else { throw ToolNotFound(tool: command.tool) }

        let environment = [
            "HOME": home.path(percentEncoded: false),
            "PATH": searchPaths.joined(separator: ":"),
            "TMPDIR": NSTemporaryDirectory(),
        ].merging(command.environment) { $1 }
        let result = try await ProcessLauncher.run(
            executable, command.arguments, environment: environment, timeout: timeout)
        return CommandResult(exitCode: result.exitCode, errorOutput: result.errorText)
    }
}
