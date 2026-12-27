import Foundation
import TamarindCore

public struct GitError: Error, Equatable, CustomStringConvertible {
    public let message: String
    public var description: String { "git: \(message)" }
}

public final class LocalGit: GitInspecting {
    private let home: URL

    public init(home: URL) {
        self.home = home
    }

    public func status(of directory: URL) async throws -> GitStatus {
        let project = directory.deletingLastPathComponent().path(percentEncoded: false)
        let name = "./" + directory.lastPathComponent

        let tracked = try await git(["ls-files", "--cached", "-z", "--", name], in: project)
        guard tracked.exitCode == 0 else {
            // Git says the same about a damaged repository, whose tracked files are then unknown.
            if tracked.errorText.contains("not a git repository"), !hasRepositoryMarker(above: directory) {
                return .notInRepository
            }
            throw GitError(message: tracked.errorText)
        }
        guard tracked.output.isEmpty else { return .containsTrackedFiles }

        let ignored = try await git(["check-ignore", "--quiet", "--", name], in: project)
        switch ignored.exitCode {
        case 0: return .ignored
        case 1: return .untracked
        default: throw GitError(message: ignored.errorText)
        }
    }

    private func hasRepositoryMarker(above directory: URL) -> Bool {
        var folder = directory.standardizedFileURL
        while folder.path != "/" {
            folder.deleteLastPathComponent()
            if FileManager.default.fileExists(atPath: folder.appending(path: ".git").path) { return true }
        }
        return false
    }

    private func git(_ arguments: [String], in directory: String) async throws -> ProcessOutput {
        try await ProcessLauncher.run(
            "/usr/bin/git",
            // A repository may name a program to run as its file system monitor.
            ["-C", directory, "-c", "core.fsmonitor=false"] + arguments,
            environment: [
                "HOME": home.path(percentEncoded: false),
                "PATH": "/usr/bin:/bin",
                "LC_ALL": "C",
                "GIT_OPTIONAL_LOCKS": "0",
            ],
            timeout: 30
        )
    }
}
