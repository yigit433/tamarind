public enum LoginItemStatus: Sendable {
    case enabled
    case disabled
    /// Registered, but switched off in System Settings.
    case needsApproval
}

/// Opens the app when the user logs in.
public protocol LoginItem: Sendable {
    var status: LoginItemStatus { get }
    func setEnabled(_ isEnabled: Bool) throws
}
