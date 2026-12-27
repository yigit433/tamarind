import Foundation

enum PathRules {
    /// Neither these folders nor the ones that contain them are ever cleaned.
    private static let protectedHomeFolders = [
        "", "Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures", "Public",
        "Library/Application Support", "Library/Caches", "Library/Containers", "Library/Keychains",
        "Library/Mail", "Library/Messages", "Library/Mobile Documents", "Library/Preferences",
        ".config", ".gnupg", ".ssh",
    ]

    /// Path without trailing slashes.
    static func path(of url: URL) -> String {
        var path = url.path(percentEncoded: false)
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }

    static func isProtected(_ path: String, home: String) -> Bool {
        protectedHomeFolders.contains { folder in
            let protected = folder.isEmpty ? home : "\(home)/\(folder)"
            return protected == path || protected.hasPrefix(path + "/")
        }
    }

    /// Checks shared by every directory target: a real directory, reached without links below `base`,
    /// that is not itself a repository.
    static func directoryProblem(at url: URL, below base: String, fileSystem: any FileSystem) -> RejectionReason? {
        do {
            switch try fileSystem.kind(at: url) {
            case .directory: break
            case .symbolicLink: return .symbolicLink
            case .file, .other, nil: return .notADirectory
            }
            // A link higher up would lead the cleanup out of the known location.
            let expected = try fileSystem.resolvedPath(of: URL(filePath: base)) + path(of: url).dropFirst(base.count)
            guard try fileSystem.resolvedPath(of: url) == expected else { return .symbolicLink }
            return try fileSystem.kind(at: url.appending(path: ".git")) == nil ? nil : .gitRepository
        } catch {
            return .unreadable(String(describing: error))
        }
    }
}
