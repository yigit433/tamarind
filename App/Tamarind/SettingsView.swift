import SwiftUI
import TamarindApp

struct SettingsView: View {
    let session: CleanupSession
    @Bindable var diskSpace: DiskSpaceMonitor
    let launchAtLogin: LaunchAtLogin
    @Bindable var updater: Updater
    @State private var isPickingFolder = false
    @AppStorage(PreferenceKey.showsMenuBarIcon) private var showsMenuBarIcon = true

    var body: some View {
        Form {
            Section("General") {
                Toggle("Open at login", isOn: Binding(get: { launchAtLogin.isOn }, set: launchAtLogin.set))
                if launchAtLogin.status == .needsApproval {
                    settingsHint("Allow Tamarind in System Settings under Login Items.", pane: .loginItems)
                }
                if let message = launchAtLogin.errorMessage {
                    Text(verbatim: message).font(.callout).foregroundStyle(.red)
                }
                Toggle("Show in menu bar", isOn: $showsMenuBarIcon)
            }

            Section("Disk space") {
                Toggle("Warn when space is low", isOn: $diskSpace.isEnabled)
                Picker("Warn below", selection: $diskSpace.threshold) {
                    ForEach(DiskSpaceMonitor.thresholds, id: \.self) { Text(verbatim: $0.sizeText).tag($0) }
                }
                .disabled(!diskSpace.isEnabled)
                if diskSpace.isEnabled, !diskSpace.isPermitted {
                    settingsHint("Notifications are off for Tamarind.", pane: .notifications)
                }
            }

            Section("Project folders") {
                ForEach(session.projectFolders, id: \.self) { folder in
                    LabeledContent {
                        Button("Remove", systemImage: "minus.circle") { session.removeProjectFolder(folder) }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    } label: {
                        Text(verbatim: (folder.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath)
                    }
                }
                Button("Add Project Folder…") { isPickingFolder = true }
            }
            .disabled(session.isCleaning)

            if updater.isAvailable {
                Section("Updates") {
                    Toggle("Check for updates automatically", isOn: $updater.checksAutomatically)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .frame(minHeight: 420)
        .onAppear(perform: launchAtLogin.refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
            Task { await diskSpace.refreshPermission() }
        }
        .task(id: diskSpace.isEnabled) { await diskSpace.refreshPermission() }
        .fileImporter(
            isPresented: $isPickingFolder, allowedContentTypes: [.folder], allowsMultipleSelection: true
        ) { result in
            if let urls = try? result.get() { session.addProjectFolders(urls) }
        }
    }

    private func settingsHint(_ message: LocalizedStringKey, pane: SettingsPane) -> some View {
        LabeledContent {
            Button("Open System Settings") { NSWorkspace.shared.open(pane.url) }
        } label: {
            Text(message).font(.callout).foregroundStyle(.orange)
        }
    }
}

private enum SettingsPane: String {
    case loginItems = "com.apple.LoginItems-Settings.extension"
    case notifications = "com.apple.Notifications-Settings.extension"

    var url: URL { URL(string: "x-apple.systempreferences:\(rawValue)")! }
}
