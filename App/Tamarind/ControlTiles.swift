import SwiftUI
import TamarindApp
import TamarindCore

struct TitledSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            content
        }
    }
}

extension View {
    func tile() -> some View {
        padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 9))
    }
}

struct SwitchTile: View {
    let id: SystemSwitch
    let controls: ControlPanel

    private var isOn: Bool { controls.isOn[id] ?? false }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: id.symbol)
                .foregroundStyle(isOn ? IconStyle.on : IconStyle.off)
                .frame(width: 28, height: 28)
                .background(isOn ? Color.orange : Color.secondary.opacity(0.2), in: .rect(cornerRadius: 7))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(id.title)
                controls.detail(of: id).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if id == .keepAwake { DurationMenu(controls: controls).labelStyle(.iconOnly) }
            SystemToggle(id: id, controls: controls)
        }
        .tile()
    }
}

struct SystemToggle: View {
    let id: SystemSwitch
    let controls: ControlPanel

    var body: some View {
        Toggle(id.title, isOn: Binding(
            get: { controls.isOn[id] ?? false },
            set: { value in Task { await controls.set(id, to: value) } }
        ))
        .labelsHidden()
        .toggleStyle(.switch)
        .controlSize(.small)
        .disabled(controls.isBusy || controls.isOn[id] == nil)
    }
}

extension ControlPanel {
    func detail(of id: SystemSwitch) -> Text {
        if id == .keepAwake, let end = awakeUntil {
            Text("On until \(end.formatted(date: .omitted, time: .shortened))")
        } else {
            Text(id.detail)
        }
    }
}

private enum IconStyle {
    static let on = AnyShapeStyle(.white)
    static let off = AnyShapeStyle(.primary)
}

struct DurationMenu: View {
    let controls: ControlPanel

    var body: some View {
        Menu {
            Button("Until turned off") { start(nil) }
            Button("15 minutes") { start(15) }
            Button("30 minutes") { start(30) }
            Button("1 hour") { start(60) }
            Button("2 hours") { start(120) }
        } label: {
            Label("Duration", systemImage: "timer")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(controls.isBusy)
    }

    private func start(_ minutes: Double?) {
        Task { await controls.keepAwake(for: minutes.map { $0 * 60 }) }
    }
}

struct FailureBanner: View {
    let failure: ControlError

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label { Text(failure.title) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            if case .failed(let message) = failure {
                Text(verbatim: message).font(.caption).foregroundStyle(.secondary).lineLimit(3)
            }
            if let settings = failure.settingsURL {
                Button("Open System Settings") { NSWorkspace.shared.open(settings) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Rereads the switches whenever a window comes to the front, because they can change elsewhere.
    func refreshesControls(_ controls: ControlPanel) -> some View {
        task { await controls.refresh() }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
                Task { await controls.refresh() }
            }
    }
}
