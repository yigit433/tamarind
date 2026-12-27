import Foundation
import Testing
import TamarindCore
import TamarindSystem

final class LocalFileSystemTests {
    private let root: URL
    private let fileSystem = LocalFileSystem()

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "tamarind-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    @discardableResult
    private func write(_ path: String, bytes: Int) throws -> URL {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 7, count: bytes).write(to: url)
        return url
    }

    private func du(_ url: URL) throws -> Int64 {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/du")
        process.arguments = ["-s", url.path(percentEncoded: false)]
        process.environment = ["BLOCKSIZE": "512"]
        process.standardOutput = pipe
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return try #require(Int64(output.prefix { $0.isNumber })) * 512
    }

    @Test func matchesDuWithHardLinksSymlinksAndSparseFiles() throws {
        let original = try write("a/data.bin", bytes: 300_000)
        try write("a/b/small.txt", bytes: 10)
        try write("çöp klasörü/dosya", bytes: 9_000)
        try FileManager.default.linkItem(at: original, to: root.appending(path: "a/hard.bin"))
        try FileManager.default.createSymbolicLink(
            at: root.appending(path: "usr"), withDestinationURL: URL(filePath: "/usr"))
        let sparse = try FileHandle(forWritingTo: write("sparse.raw", bytes: 0))
        try sparse.truncate(atOffset: 500_000_000)
        try sparse.close()

        let usage = try fileSystem.diskUsage(of: root)
        #expect(usage.allocatedBytes == (try du(root)))
        #expect(usage.allocatedBytes < 600_000)
        #expect(usage.unreadableEntries == 0)
    }

    @Test func reportsUnreadableDirectories() throws {
        let locked = try write("locked/file", bytes: 10).deletingLastPathComponent()
        #expect(chmod(locked.path(percentEncoded: false), 0) == 0)
        defer { chmod(locked.path(percentEncoded: false), 0o700) }

        #expect(try fileSystem.diskUsage(of: root).unreadableEntries == 1)
        #expect(throws: FileSystemError.self) { try fileSystem.diskUsage(of: locked) }
    }

    @Test func kindDoesNotFollowSymbolicLinks() throws {
        let file = try write("file", bytes: 1)
        let link = root.appending(path: "link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: root)

        #expect(try fileSystem.kind(at: root) == .directory)
        #expect(try fileSystem.kind(at: file) == .file)
        #expect(try fileSystem.kind(at: link) == .symbolicLink)
        #expect(try fileSystem.kind(at: root.appending(path: "missing")) == nil)
    }

    @Test func trailingSlashDoesNotFollowSymbolicLinks() throws {
        try write("real/data", bytes: 100_000)
        try FileManager.default.createSymbolicLink(
            at: root.appending(path: "link"), withDestinationURL: root.appending(path: "real"))
        let link = root.appending(path: "link", directoryHint: .isDirectory)

        #expect(try fileSystem.kind(at: link) == .symbolicLink)
        #expect(try fileSystem.diskUsage(of: link).allocatedBytes == 0)
    }

    @Test func missingRootThrows() {
        #expect(throws: FileSystemError.self) {
            try fileSystem.diskUsage(of: root.appending(path: "missing"))
        }
    }
}
