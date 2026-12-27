import Observation
import TamarindCore

/// State behind the "open at login" setting.
@MainActor
@Observable
public final class LaunchAtLogin {
    public private(set) var status: LoginItemStatus
    public private(set) var errorMessage: String?
    private let item: any LoginItem

    public init(item: any LoginItem) {
        self.item = item
        self.status = item.status
    }

    /// A login item waiting for approval counts as on, so that it can be switched off again.
    public var isOn: Bool { status != .disabled }

    /// System Settings can change it too.
    public func refresh() {
        status = item.status
    }

    public func set(_ isOn: Bool) {
        errorMessage = nil
        do {
            try item.setEnabled(isOn)
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }
}
