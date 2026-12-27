import Foundation

@MainActor
public protocol DiskWarningStoring: AnyObject {
    var isEnabled: Bool { get set }
    /// Free space in bytes below which to warn.
    var threshold: Int64 { get set }
    var lastWarning: Date? { get set }
}

public final class UserDefaultsDiskWarningStore: DiskWarningStoring {
    private enum Key {
        static let isEnabled = "warnsAboutDiskSpace"
        static let threshold = "diskWarningThreshold"
        static let lastWarning = "lastDiskWarning"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var isEnabled: Bool {
        get { defaults.object(forKey: Key.isEnabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.isEnabled) }
    }

    public var threshold: Int64 {
        get { (defaults.object(forKey: Key.threshold) as? NSNumber)?.int64Value ?? 20_000_000_000 }
        set { defaults.set(NSNumber(value: newValue), forKey: Key.threshold) }
    }

    public var lastWarning: Date? {
        get { defaults.object(forKey: Key.lastWarning) as? Date }
        set { defaults.set(newValue, forKey: Key.lastWarning) }
    }
}
