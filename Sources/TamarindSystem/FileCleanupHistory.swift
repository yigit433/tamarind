import Darwin
import Foundation
import TamarindCore

/// Keeps one JSON object per line, readable only by the user.
public final class FileCleanupHistory: CleanupHistory {
    private let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static func defaultURL(home: URL) -> URL {
        home.appending(path: "Library/Application Support/Tamarind/history.jsonl")
    }

    /// Lines that cannot be read, such as one cut off by a power loss, are left out.
    public func records() throws -> [CleanupRecord] {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try Data(contentsOf: url).split(separator: UInt8(ascii: "\n")).compactMap {
            try? decoder.decode(CleanupRecord.self, from: Data($0))
        }
    }

    public func append(_ record: CleanupRecord) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let line = try encoder.encode(record) + Data("\n".utf8)

        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let path = url.path(percentEncoded: false)
        let descriptor = open(path, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard descriptor >= 0 else { throw FileSystemError(path: path, code: errno) }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        try handle.write(contentsOf: line)
        try handle.synchronize()
    }
}
