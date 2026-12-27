import Foundation

/// Approves only low-risk directories at locations known in advance.
public final class CacheSafetyPolicy: SafetyPolicy {
    private let home: String
    private let allowedPaths: Set<String>
    private let fileSystem: any FileSystem

    public init(home: URL, allowedLocations: [URL], fileSystem: any FileSystem) {
        self.home = PathRules.path(of: home)
        self.allowedPaths = Set(allowedLocations.map(PathRules.path))
        self.fileSystem = fileSystem
    }

    public func evaluate(_ target: CleanupTarget) -> SafetyVerdict {
        guard target.risk == .low else { return .rejected(.riskNotAllowed(target.risk)) }
        switch target.method {
        case .removeContents, .command: break
        case .moveToTrash, .docker: return .rejected(.methodNotAllowed)
        }
        guard let url = target.url else { return .rejected(.unknownLocation) }

        let path = PathRules.path(of: url)
        guard allowedPaths.contains(path), !path.split(separator: "/").contains("..") else {
            return .rejected(.unknownLocation)
        }
        guard path.hasPrefix(home + "/"), !PathRules.isProtected(path, home: home) else {
            return .rejected(.protectedLocation)
        }
        return PathRules.directoryProblem(at: url, below: home, fileSystem: fileSystem)
            .map(SafetyVerdict.rejected) ?? .approved
    }
}
