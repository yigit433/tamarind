import Foundation

/// A folder that a tool generates inside a project, and the evidence needed to believe it.
public struct ProjectArtifact: Sendable, Hashable {
    public let directoryName: String
    public let name: String
    /// At least one of these files must sit next to the folder, so that it can be generated again.
    public let siblingFiles: Set<String>
    /// This file must be inside the folder.
    public let innerFile: String?
    /// The name alone is ambiguous, so git must ignore the folder.
    public let mustBeIgnored: Bool

    public init(
        directoryName: String, name: String, siblingFiles: Set<String>,
        innerFile: String? = nil, mustBeIgnored: Bool = false
    ) {
        self.directoryName = directoryName
        self.name = name
        self.siblingFiles = siblingFiles
        self.innerFile = innerFile
        self.mustBeIgnored = mustBeIgnored
    }
}

public enum GitStatus: Sendable, Equatable {
    case notInRepository
    case containsTrackedFiles
    case ignored
    case untracked
}

public protocol GitInspecting: Sendable {
    func status(of directory: URL) async throws -> GitStatus
}

/// Folders that belong to apps and the system rather than to the user's projects.
public enum ProjectBoundary {
    private static let bundleExtensions: Set<String> = [
        "app", "appex", "bundle", "framework", "photoslibrary", "plugin", "xcframework",
    ]

    /// Hidden folders hold installed tools, such as editor extensions with their own `node_modules`.
    public static func excludes(folderNamed name: String) -> Bool {
        name.hasPrefix(".") || bundleExtensions.contains((name as NSString).pathExtension.lowercased())
    }
}
