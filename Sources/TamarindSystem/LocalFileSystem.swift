import Darwin
import Foundation
import TamarindCore

public struct FileSystemError: Error, Equatable, CustomStringConvertible {
    public let path: String
    public let code: Int32

    public var description: String { "\(path): \(String(cString: strerror(code)))" }
}

public final class LocalFileSystem: FileSystem {
    private struct HardLink: Hashable {
        let device: dev_t
        let inode: ino_t
    }

    /// `st_blocks` is always expressed in 512-byte units.
    private static let blockSize: Int64 = 512

    public init() {}

    /// Drops trailing slashes: with one, the system calls resolve a symbolic link instead of reporting it.
    private static func path(of url: URL) -> String {
        var path = url.path(percentEncoded: false)
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        return path
    }

    public func kind(at url: URL) throws -> FileKind? {
        let path = Self.path(of: url)
        var info = stat()
        guard lstat(path, &info) == 0 else {
            let code = errno
            if code == ENOENT || code == ENOTDIR { return nil }
            throw FileSystemError(path: path, code: code)
        }
        return FileKind(info)
    }

    public func entries(of url: URL) throws -> [DirectoryEntry] {
        let path = Self.path(of: url)
        guard let stream = opendir(path) else { throw FileSystemError(path: path, code: errno) }
        defer { closedir(stream) }

        var entries: [DirectoryEntry] = []
        while let entry = readdir(stream) {
            let length = Int(entry.pointee.d_namlen)
            let name = withUnsafeBytes(of: &entry.pointee.d_name) { String(decoding: $0.prefix(length), as: UTF8.self) }
            var info = stat()
            guard name != ".", name != "..",
                  fstatat(dirfd(stream), name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            // Listing a cloud-only folder would download it.
            let isCloudOnly = info.st_flags & UInt32(SF_DATALESS) != 0
            entries.append(DirectoryEntry(
                name: name,
                kind: isCloudOnly ? .other : FileKind(info),
                modified: Date(timeIntervalSince1970: TimeInterval(info.st_mtimespec.tv_sec))
            ))
        }
        return entries
    }

    public func identity(of url: URL) throws -> FileIdentity {
        let path = Self.path(of: url)
        var info = stat()
        guard lstat(path, &info) == 0 else { throw FileSystemError(path: path, code: errno) }
        return FileIdentity(info)
    }

    public func resolvedPath(of url: URL) throws -> String {
        let path = Self.path(of: url)
        guard let resolved = realpath(path, nil) else { throw FileSystemError(path: path, code: errno) }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Never follows symbolic links and counts hard-linked files once.
    public func diskUsage(of url: URL) throws -> DiskUsage {
        let path = Self.path(of: url)
        let root = strdup(path)
        defer { free(root) }
        var arguments = [root, nil]
        guard let stream = fts_open(&arguments, FTS_PHYSICAL | FTS_NOCHDIR, nil) else {
            throw FileSystemError(path: path, code: errno)
        }
        defer { fts_close(stream) }

        var blocks: Int64 = 0
        var unreadable = 0
        var visited = 0
        var hardLinks: Set<HardLink> = []

        while true {
            errno = 0
            guard let entry = fts_read(stream) else {
                guard errno == 0 else { throw FileSystemError(path: path, code: errno) }
                break
            }
            visited += 1
            if visited.isMultiple(of: 1024) { try Task.checkCancellation() }

            switch Int32(entry.pointee.fts_info) {
            case FTS_D, FTS_DC:
                continue // Directories are counted on the way out.
            case FTS_DNR, FTS_ERR, FTS_NS:
                if entry.pointee.fts_level == 0 {
                    throw FileSystemError(path: path, code: entry.pointee.fts_errno)
                }
                unreadable += 1
            case FTS_DP:
                blocks += entry.pointee.fts_statp.pointee.st_blocks
            default:
                let info = entry.pointee.fts_statp.pointee
                if info.st_nlink > 1 {
                    let link = HardLink(device: info.st_dev, inode: info.st_ino)
                    guard hardLinks.insert(link).inserted else { continue }
                }
                blocks += info.st_blocks
            }
        }
        return DiskUsage(allocatedBytes: blocks * Self.blockSize, unreadableEntries: unreadable)
    }
}

extension FileKind {
    init(_ info: stat) {
        switch info.st_mode & S_IFMT {
        case S_IFDIR: self = .directory
        case S_IFREG: self = .file
        case S_IFLNK: self = .symbolicLink
        default: self = .other
        }
    }
}

extension FileIdentity {
    init(_ info: stat) {
        self.init(
            device: info.st_dev,
            inode: info.st_ino,
            modifiedSeconds: info.st_mtimespec.tv_sec,
            modifiedNanoseconds: info.st_mtimespec.tv_nsec
        )
    }
}
