import Foundation

public enum FileKind: Sendable, Equatable {
    case directory
    case file
    case symbolicLink
    case other
}

public struct DiskUsage: Sendable, Equatable {
    /// Space allocated on disk, counted the way `du` does.
    public let allocatedBytes: Int64
    /// Entries that could not be read. When non-zero, `allocatedBytes` is a lower bound.
    public let unreadableEntries: Int

    public init(allocatedBytes: Int64, unreadableEntries: Int = 0) {
        self.allocatedBytes = allocatedBytes
        self.unreadableEntries = unreadableEntries
    }
}

public struct DirectoryEntry: Sendable, Equatable {
    public let name: String
    public let kind: FileKind
    public let modified: Date

    public init(name: String, kind: FileKind, modified: Date) {
        self.name = name
        self.kind = kind
        self.modified = modified
    }
}

/// Tells whether a path still leads to the same, unmodified item.
public struct FileIdentity: Sendable, Hashable {
    public let device: Int32
    public let inode: UInt64
    public let modifiedSeconds: Int
    public let modifiedNanoseconds: Int

    public init(device: Int32, inode: UInt64, modifiedSeconds: Int, modifiedNanoseconds: Int) {
        self.device = device
        self.inode = inode
        self.modifiedSeconds = modifiedSeconds
        self.modifiedNanoseconds = modifiedNanoseconds
    }
}

/// Read-only view of the disk.
public protocol FileSystem: Sendable {
    /// Kind of the item itself, without following symbolic links. `nil` when nothing is there.
    func kind(at url: URL) throws -> FileKind?
    /// Direct children, unsorted. Folders that exist only in the cloud are reported as `.other`.
    func entries(of url: URL) throws -> [DirectoryEntry]
    func diskUsage(of url: URL) throws -> DiskUsage
    /// Identity of the item itself, without following symbolic links.
    func identity(of url: URL) throws -> FileIdentity
    /// Absolute path with every symbolic link resolved.
    func resolvedPath(of url: URL) throws -> String
}
