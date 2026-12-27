import Testing
import TamarindApp
import TamarindCore

@MainActor
struct LaunchAtLoginTests {
    private final class Item: LoginItem, @unchecked Sendable {
        struct Refused: Error {}
        var status = LoginItemStatus.disabled
        var statusWhenEnabled = LoginItemStatus.enabled
        var refuses = false

        func setEnabled(_ isEnabled: Bool) throws {
            if refuses { throw Refused() }
            status = isEnabled ? statusWhenEnabled : .disabled
        }
    }

    private let item = Item()

    @Test func followsTheRealStatus() {
        let launch = LaunchAtLogin(item: item)
        #expect(!launch.isOn)
        launch.set(true)
        #expect(launch.isOn && launch.status == .enabled)
        item.status = .disabled
        launch.refresh()
        #expect(!launch.isOn)
    }

    @Test func waitingForApprovalCanBeSwitchedOff() {
        item.statusWhenEnabled = .needsApproval
        let launch = LaunchAtLogin(item: item)
        launch.set(true)
        #expect(launch.isOn && launch.status == .needsApproval)
        launch.set(false)
        #expect(!launch.isOn)
    }

    @Test func refusalStaysOffAndIsShown() {
        item.refuses = true
        let launch = LaunchAtLogin(item: item)
        launch.set(true)
        #expect(!launch.isOn && launch.errorMessage != nil)
        item.refuses = false
        launch.set(true)
        #expect(launch.isOn && launch.errorMessage == nil)
    }
}
