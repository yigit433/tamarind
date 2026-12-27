import Foundation
import TamarindCore

/// Generated folders in the projects below one folder the user picked.
public final class ProjectCleaner: CleanupProvider {
    public static let artifacts = [
        ProjectArtifact(directoryName: "node_modules", name: "Node modules", siblingFiles: ["package.json"]),
        ProjectArtifact(directoryName: ".next", name: "Next.js build", siblingFiles: ["package.json"]),
        ProjectArtifact(
            directoryName: "dist", name: "Web build", siblingFiles: ["package.json"], mustBeIgnored: true),
        ProjectArtifact(directoryName: "target", name: "Rust build", siblingFiles: ["Cargo.toml"]),
        ProjectArtifact(
            directoryName: ".venv", name: "Python environment",
            siblingFiles: ["pyproject.toml", "requirements.txt", "setup.py"], innerFile: "pyvenv.cfg"),
        ProjectArtifact(directoryName: "Pods", name: "CocoaPods", siblingFiles: ["Podfile"]),
    ]

    public var id: String { "projects:\(root.path(percentEncoded: false))" }
    private let root: URL
    private let homeLibrary: URL
    private let fileSystem: any FileSystem

    public init(root: URL, home: URL, fileSystem: any FileSystem) {
        self.root = root
        self.homeLibrary = home.appending(path: "Library")
        self.fileSystem = fileSystem
    }

    public func targets() throws -> [CleanupTarget] {
        var targets: [CleanupTarget] = []
        _ = try visit(root, entries: try fileSystem.entries(of: root), into: &targets)
        return targets
    }

    /// Returns when anything outside the generated folders last changed.
    private func visit(
        _ directory: URL, entries: [DirectoryEntry], into targets: inout [CleanupTarget]
    ) throws -> Date {
        try Task.checkCancellation()
        let files = Set(entries.lazy.filter { $0.kind == .file }.map(\.name))
        var lastActivity = entries.lazy.filter { $0.kind == .file && $0.name != ".DS_Store" }
            .map(\.modified).max() ?? .distantPast
        var found: [(ProjectArtifact, URL)] = []

        for entry in entries where entry.kind == .directory {
            let url = directory.appending(path: entry.name, directoryHint: .isDirectory)
            if let artifact = Self.artifacts.first(where: {
                $0.directoryName == entry.name && !$0.siblingFiles.isDisjoint(with: files)
            }) {
                found.append((artifact, url))
                continue
            }
            guard entry.name != "node_modules", !ProjectBoundary.excludes(folderNamed: entry.name),
                  url.standardizedFileURL.path != homeLibrary.standardizedFileURL.path,
                  // A folder that cannot be listed hides its projects but must not end the search.
                  let children = try? fileSystem.entries(of: url) else { continue }
            lastActivity = max(lastActivity, try visit(url, entries: children, into: &targets))
        }

        for (artifact, url) in found {
            targets.append(CleanupTarget(
                id: "project:\(url.path(percentEncoded: false))",
                name: artifact.name,
                url: url,
                category: .projectOutput,
                risk: .medium,
                method: .moveToTrash,
                lastActivity: lastActivity
            ))
        }
        return lastActivity
    }
}
