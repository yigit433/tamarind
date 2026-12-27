/// A tool's own cleanup command.
public struct ToolCommand: Sendable, Hashable {
    public let tool: String
    public let arguments: [String]
    /// Variables pinning the tool to the target location, so it cannot clean anywhere else.
    public let environment: [String: String]

    public init(tool: String, arguments: [String], environment: [String: String]) {
        self.tool = tool
        self.arguments = arguments
        self.environment = environment
    }
}

public enum CleanupMethod: Sendable, Hashable {
    /// Permanently removes everything inside the directory and keeps the directory itself.
    case removeContents
    case command(ToolCommand)
    /// Moves the whole directory to the Trash. Space is released when the Trash is emptied.
    case moveToTrash
    case docker

    public var summary: String {
        switch self {
        case .removeContents: "remove contents"
        case .command(let command): ([command.tool] + command.arguments).joined(separator: " ")
        case .moveToTrash: "move to Trash"
        case .docker: "Docker Engine"
        }
    }
}
