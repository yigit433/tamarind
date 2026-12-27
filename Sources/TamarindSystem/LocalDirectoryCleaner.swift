import Darwin
import Foundation
import TamarindCore

/// Deletes through open directory handles, so swapping a folder for a symbolic link
/// during the cleanup cannot redirect it elsewhere.
public final class LocalDirectoryCleaner: DirectoryCleaning {
    public struct IdentityMismatch: Error, Equatable {}

    private struct Progress {
        var freedBytes: Int64 = 0
        var failedEntries = 0
        var firstFailure: String?
        var isCancelled = false

        mutating func fail(_ path: String, _ code: Int32) {
            failedEntries += 1
            if firstFailure == nil { firstFailure = FileSystemError(path: path, code: code).description }
        }
    }

    private let fileSystem = LocalFileSystem()

    public init() {}

    public func removeContents(of url: URL, matching identity: FileIdentity) throws -> RemovalResult {
        let path = try fileSystem.resolvedPath(of: url)
        let descriptor = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW_ANY)
        guard descriptor >= 0 else { throw FileSystemError(path: path, code: errno) }

        var info = stat()
        guard fstat(descriptor, &info) == 0, FileIdentity(info) == identity else {
            close(descriptor)
            throw IdentityMismatch()
        }

        var progress = Progress()
        empty(descriptor, path: path, device: info.st_dev, progress: &progress)
        return RemovalResult(
            freedBytes: progress.freedBytes,
            failedEntries: progress.failedEntries,
            firstFailure: progress.firstFailure,
            wasCancelled: progress.isCancelled
        )
    }

    /// Takes ownership of `descriptor`.
    private func empty(_ descriptor: Int32, path: String, device: dev_t, progress: inout Progress) {
        guard let stream = fdopendir(descriptor) else {
            progress.fail(path, errno)
            close(descriptor)
            return
        }
        defer { closedir(stream) }

        for name in entryNames(in: stream) {
            if Task.isCancelled { progress.isCancelled = true }
            if progress.isCancelled { return }
            remove(name, from: descriptor, parentPath: path, device: device, progress: &progress)
        }
    }

    private func remove(
        _ name: [CChar], from parent: Int32, parentPath: String, device: dev_t, progress: inout Progress
    ) {
        let path = parentPath + "/" + name.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        var info = stat()
        guard fstatat(parent, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else {
            if errno != ENOENT { progress.fail(path, errno) }
            return
        }

        guard info.st_mode & S_IFMT == S_IFDIR else {
            guard unlinkat(parent, name, 0) == 0 else {
                if errno != ENOENT { progress.fail(path, errno) }
                return
            }
            // Space is only released with the last hard link.
            if info.st_nlink == 1 { progress.freedBytes += info.st_blocks * 512 }
            return
        }

        // Another volume mounted inside the cache is not part of the cache.
        guard info.st_dev == device else { return progress.fail(path, EXDEV) }
        let child = openat(parent, name, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
        guard child >= 0 else { return progress.fail(path, errno) }
        var childInfo = stat()
        guard fstat(child, &childInfo) == 0, childInfo.st_dev == info.st_dev, childInfo.st_ino == info.st_ino else {
            close(child)
            return progress.fail(path, ESTALE)
        }

        // Go keeps its module folders read-only, which would block removing their entries.
        if childInfo.st_mode & S_IRWXU != S_IRWXU { _ = fchmod(child, childInfo.st_mode & 0o7777 | S_IRWXU) }

        let failuresBefore = progress.failedEntries
        empty(child, path: path, device: device, progress: &progress)
        guard !progress.isCancelled, progress.failedEntries == failuresBefore else { return }
        if unlinkat(parent, name, AT_REMOVEDIR) != 0, errno != ENOENT { progress.fail(path, errno) }
    }

    /// Reads all names up front: deleting while iterating can skip entries.
    private func entryNames(in stream: UnsafeMutablePointer<DIR>) -> [[CChar]] {
        var names: [[CChar]] = []
        while let entry = readdir(stream) {
            let length = Int(entry.pointee.d_namlen)
            let name = withUnsafeBytes(of: &entry.pointee.d_name) { bytes in
                bytes.prefix(length).map { CChar(bitPattern: $0) } + [0]
            }
            if name != [46, 0], name != [46, 46, 0] { names.append(name) }
        }
        return names
    }
}
