import Foundation
import Testing
import TamarindSystem

/// Uses the real Trash, so it only runs on a throwaway volume named by the caller.
struct LocalTrashTests {
    private static let volume = ProcessInfo.processInfo.environment["TAMARIND_TRASH_VOLUME"]

    @Test(.enabled(if: volume != nil, "TAMARIND_TRASH_VOLUME is not set"))
    func movesTheFolderToTheVolumesTrash() throws {
        let volume = URL(filePath: try #require(Self.volume), directoryHint: .isDirectory)
        let folder = volume.appending(path: "web/node_modules", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: folder.appending(path: "file"))
        let fileSystem = LocalFileSystem()
        let stale = try fileSystem.identity(of: volume)

        #expect(throws: LocalTrash.IdentityMismatch.self) { try LocalTrash().moveToTrash(folder, matching: stale) }
        let place = try LocalTrash().moveToTrash(folder, matching: try fileSystem.identity(of: folder))

        #expect(try fileSystem.kind(at: folder) == nil)
        #expect(place.path.hasPrefix(volume.path + "/.Trashes/"))
        #expect(FileManager.default.fileExists(atPath: place.appending(path: "file").path))
    }
}
