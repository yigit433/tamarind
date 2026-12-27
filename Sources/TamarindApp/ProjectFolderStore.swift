import Foundation

@MainActor
public protocol ProjectFolderStoring: AnyObject {
    var folders: [URL] { get set }
}

public final class UserDefaultsProjectFolderStore: ProjectFolderStoring {
    private static let key = "projectFolders"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var folders: [URL] {
        get {
            (defaults.stringArray(forKey: Self.key) ?? []).map { URL(filePath: $0, directoryHint: .isDirectory) }
        }
        set {
            defaults.set(newValue.map { $0.path(percentEncoded: false) }, forKey: Self.key)
        }
    }
}
