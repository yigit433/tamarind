import AppKit
import TamarindApp
import UserNotifications

@MainActor
final class DiskWarningNotifier: NSObject, DiskWarningNotifying {
    private static let identifier = "disk-space"
    private let center = UNUserNotificationCenter.current()

    override init() {
        super.init()
        center.delegate = self
    }

    func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func warn(freeBytes: Int64, cleanableBytes: Int64) async throws {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Your disk is almost full")
        content.body = String(
            localized: "\(freeBytes.sizeText) free. Tamarind found \(cleanableBytes.sizeText) that can be cleaned.")
        content.sound = .default
        // The same identifier replaces an older warning.
        try await center.add(UNNotificationRequest(identifier: Self.identifier, content: content, trigger: nil))
    }
}

extension DiskWarningNotifier: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        await MainWindow.open()
    }
}
