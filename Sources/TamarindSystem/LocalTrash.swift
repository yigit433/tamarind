import Foundation
import TamarindCore

public final class LocalTrash: Trashing {
    public struct IdentityMismatch: Error, Equatable {}

    private let fileSystem = LocalFileSystem()

    public init() {}

    public func moveToTrash(_ url: URL, matching identity: FileIdentity) throws -> URL {
        guard try fileSystem.identity(of: url) == identity else { throw IdentityMismatch() }
        var destination: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &destination)
        return destination as URL? ?? url
    }
}
