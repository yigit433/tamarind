import Foundation

/// Approves generated folders inside the project folders the user picked, and only for the Trash.
public final class ProjectSafetyPolicy: SafetyPolicy {
    private let home: String
    private let roots: [String]
    private let artifacts: [String: ProjectArtifact]
    private let fileSystem: any FileSystem
    private let git: any GitInspecting

    public init(
        home: URL, roots: [URL], artifacts: [ProjectArtifact],
        fileSystem: any FileSystem, git: any GitInspecting
    ) {
        self.home = PathRules.path(of: home)
        self.roots = roots.map(PathRules.path)
        self.artifacts = Dictionary(uniqueKeysWithValues: artifacts.map { ($0.directoryName, $0) })
        self.fileSystem = fileSystem
        self.git = git
    }

    public func evaluate(_ target: CleanupTarget) async -> SafetyVerdict {
        guard target.risk != .high else { return .rejected(.riskNotAllowed(target.risk)) }
        guard target.method == .moveToTrash else { return .rejected(.methodNotAllowed) }
        guard let url = target.url else { return .rejected(.unknownLocation) }

        let path = PathRules.path(of: url)
        guard let root = roots.first(where: { path.hasPrefix($0 + "/") }) else {
            return .rejected(.unknownLocation)
        }
        let folders = path.dropFirst(root.count).split(separator: "/").map(String.init)
        guard let artifact = folders.last.flatMap({ artifacts[$0] }),
              !folders.dropLast().contains(where: ProjectBoundary.excludes) else {
            return .rejected(.unknownLocation)
        }
        guard path.hasPrefix(home + "/") || path.hasPrefix("/Volumes/"),
              !path.hasPrefix(home + "/Library/"), !PathRules.isProtected(path, home: home) else {
            return .rejected(.protectedLocation)
        }
        if let problem = PathRules.directoryProblem(at: url, below: root, fileSystem: fileSystem) {
            return .rejected(problem)
        }

        do {
            guard try hasEvidence(for: artifact, at: url) else { return .rejected(.notAProject) }
            switch try await git.status(of: url) {
            case .containsTrackedFiles: return .rejected(.trackedByGit)
            case .ignored: return .approved
            case .untracked, .notInRepository:
                return artifact.mustBeIgnored ? .rejected(.notIgnoredByGit) : .approved
            }
        } catch {
            return .rejected(.unreadable(String(describing: error)))
        }
    }

    private func hasEvidence(for artifact: ProjectArtifact, at url: URL) throws -> Bool {
        let project = url.deletingLastPathComponent()
        let hasSibling = try artifact.siblingFiles.contains {
            try fileSystem.kind(at: project.appending(path: $0)) == .file
        }
        guard hasSibling, let innerFile = artifact.innerFile else { return hasSibling }
        return try fileSystem.kind(at: url.appending(path: innerFile)) == .file
    }
}
