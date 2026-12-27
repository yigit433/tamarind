import Foundation
import Testing
import TamarindCore
import TamarindSystem

struct LocalDirectoryCleanerTests {
    private let home: TemporaryHome
    private let cleaner = LocalDirectoryCleaner()

    init() throws { home = try TemporaryHome() }

    private var cache: URL { home.url.appending(path: "cache", directoryHint: .isDirectory) }

    @Test func removesLinksButNotWhatTheyPointTo() throws {
        try home.write("outside/keep")
        try home.write("cache/a/çöp/file")
        try home.write("cache/.hidden")
        try home.link("cache/a/link", to: home.url.appending(path: "outside"))
        let result = try cleaner.removeContents(of: cache, matching: try home.fileSystem.identity(of: cache))
        #expect(result.failedEntries == 0)
        #expect(try FileManager.default.contentsOfDirectory(atPath: cache.path).isEmpty)
        #expect(home.exists("outside/keep"))
    }

    @Test func filesStillLinkedElsewhereDoNotCountAsFreed() throws {
        let shared = try home.write("cache/shared", bytes: 200_000)
        try FileManager.default.linkItem(at: shared, to: home.url.appending(path: "project-copy"))
        let twin = try home.write("cache/twin", bytes: 40_960)
        try FileManager.default.linkItem(at: twin, to: cache.appending(path: "twin2"))
        let result = try cleaner.removeContents(of: cache, matching: try home.fileSystem.identity(of: cache))
        #expect(result.freedBytes == 40_960)
        #expect(home.exists("project-copy"))
    }

    @Test func refusesADifferentDirectory() throws {
        try home.write("cache/a")
        try home.write("other/a")
        let other = try home.fileSystem.identity(of: home.url.appending(path: "other"))
        #expect(throws: LocalDirectoryCleaner.IdentityMismatch.self) {
            try cleaner.removeContents(of: cache, matching: other)
        }
        #expect(home.exists("cache/a"))
    }

    @Test func reportsWhatItCannotRemoveAndContinues() throws {
        let locked = try home.write("cache/dir/locked")
        try home.write("cache/other")
        #expect(chflags(locked.path, UInt32(UF_IMMUTABLE)) == 0)
        defer { chflags(locked.path, 0) }
        let result = try cleaner.removeContents(of: cache, matching: try home.fileSystem.identity(of: cache))
        #expect(result.failedEntries == 1)
        #expect(result.firstFailure?.contains("locked") == true)
        #expect(home.exists("cache/dir/locked") && !home.exists("cache/other"))
    }
}
