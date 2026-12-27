import Sparkle
import SwiftUI

/// Sparkle, switched on only in builds that carry the public key updates are verified with.
@MainActor
@Observable
final class Updater {
    @ObservationIgnored private let controller: SPUStandardUpdaterController?

    init() {
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
        controller = key.isEmpty ? nil : SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        checksAutomatically = controller?.updater.automaticallyChecksForUpdates ?? false
    }

    var isAvailable: Bool { controller != nil }

    var checksAutomatically: Bool {
        didSet { controller?.updater.automaticallyChecksForUpdates = checksAutomatically }
    }

    func check() {
        NSApp.activate()
        controller?.checkForUpdates(nil)
    }
}

struct UpdateButton: View {
    let updater: Updater

    var body: some View {
        if updater.isAvailable {
            Button("Check for Updates…", action: updater.check)
        }
    }
}
