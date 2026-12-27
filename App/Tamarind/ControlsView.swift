import SwiftUI
import TamarindApp
import TamarindCore

struct ControlsView: View {
    let controls: ControlPanel
    @State private var isConfirmingTrash = false

    var body: some View {
        Form {
            if let failure = controls.failure {
                Section { FailureBanner(failure: failure) }
            }
            Section("Display") {
                switchRow(.darkMode, color: .indigo)
                switchRow(.keepAwake, color: .orange)
                switchRow(.hideDesktopIcons, color: .blue)
            }
            Section("Sound") {
                switchRow(.mute, color: .pink)
            }
            Section("Quick Modes") {
                modeRow(.presentation, color: .teal)
                modeRow(.focus, color: .purple)
            }
            Section("Tools") {
                ControlRow(title: QuickMode.cleaning.title, detail: Text(QuickMode.cleaning.hint),
                           symbol: QuickMode.cleaning.symbol, color: .gray) {
                    Button("Lock") { Task { await controls.apply(.cleaning) } }
                }
                ControlRow(title: "Screen Saver", detail: Text("Starts the screen saver now"),
                           symbol: "sparkles.tv", color: .cyan) {
                    Button("Start") { Task { await controls.run(.startScreenSaver) } }
                }
                ControlRow(title: "Trash", detail: Text("Permanently deletes everything in the Trash"),
                           symbol: "trash", color: .red) {
                    Button("Empty…") { isConfirmingTrash = true }
                }
            }
        }
        .formStyle(.grouped)
        .disabled(controls.isBusy)
        .confirmationDialog("Delete everything in the Trash permanently?", isPresented: $isConfirmingTrash) {
            Button("Empty Trash", role: .destructive) { Task { await controls.run(.emptyTrash) } }
            Button("Cancel", role: .cancel) {}
        }
        .refreshesControls(controls)
    }

    private func switchRow(_ id: SystemSwitch, color: Color) -> some View {
        ControlRow(title: id.title, detail: controls.detail(of: id), symbol: id.symbol, color: color) {
            if id == .keepAwake { DurationMenu(controls: controls).labelStyle(.titleOnly) }
            SystemToggle(id: id, controls: controls)
        }
    }

    private func modeRow(_ mode: QuickMode, color: Color) -> some View {
        ControlRow(title: mode.title, detail: Text(mode.hint), symbol: mode.symbol, color: color) {
            Button("Apply") { Task { await controls.apply(mode) } }
        }
    }
}

/// A System Settings style row: icon, title with an explanation, and the control on the right.
private struct ControlRow<Control: View>: View {
    let title: LocalizedStringKey
    let detail: Text
    let symbol: String
    let color: Color
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(color.gradient, in: .rect(cornerRadius: 6))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                detail.font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.vertical, 2)
    }
}
