import SwiftUI
import TamarindApp
import TamarindCore

/// Shortcuts for the menu bar. Everything else lives in the window.
struct MenuBarView: View {
    let session: CleanupSession
    let controls: ControlPanel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let failure = controls.failure { FailureBanner(failure: failure).tile() }
            ForEach(SystemSwitch.allCases, id: \.self) { SwitchTile(id: $0, controls: controls) }
            HStack {
                Text("Can be cleaned")
                Spacer()
                Text(verbatim: session.cleanableText).fontWeight(.semibold).monospacedDigit()
            }
            .tile()
            HStack {
                Button("Open Tamarind") {
                    openWindow(id: WindowID.main)
                    NSApp.activate()
                }
                .buttonStyle(.borderedProminent)
                Spacer()
                Button("Quit Tamarind") { NSApp.terminate(nil) }.buttonStyle(.borderless)
            }
            .padding(.top, 4)
        }
        .padding(12)
        .frame(width: 330)
        .refreshesControls(controls)
    }
}
