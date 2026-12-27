import ServiceManagement
import TamarindCore

public final class MainAppLoginItem: LoginItem {
    public init() {}

    public var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .requiresApproval: .needsApproval
        default: .disabled
        }
    }

    public func setEnabled(_ isEnabled: Bool) throws {
        if isEnabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
