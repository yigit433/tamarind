import Foundation

/// Resolves tool locations from the home directory and the tools' own override variables.
public struct ToolEnvironment: Sendable {
    public let home: URL
    private let variables: [String: String]

    public init(home: URL, variables: [String: String]) {
        self.home = home
        self.variables = variables
    }

    public static var current: ToolEnvironment {
        ToolEnvironment(
            home: FileManager.default.homeDirectoryForCurrentUser,
            variables: ProcessInfo.processInfo.environment
        )
    }

    /// The directory named by `variable` when it holds an absolute path, otherwise `path` under home.
    public func directory(_ variable: String? = nil, default path: String) -> URL {
        if let variable, let value = variables[variable], value.hasPrefix("/") {
            return URL(filePath: value, directoryHint: .isDirectory).standardizedFileURL
        }
        return home.appending(path: path, directoryHint: .isDirectory)
    }
}
