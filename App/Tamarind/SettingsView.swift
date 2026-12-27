import SwiftUI
import TamarindApp

struct SettingsView: View {
    let session: CleanupSession
    @Bindable var updater: Updater
    @State private var isPickingFolder = false
    @AppStorage(PreferenceKey.showsMenuBarIcon) private var showsMenuBarIcon = true

    var body: some View {
        Form {
            Section("General") {
                Toggle("Show in menu bar", isOn: $showsMenuBarIcon)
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
        .frame(minHeight: 300)
        .fileImporter(
            isPresented: $isPickingFolder, allowedContentTypes: [.folder], allowsMultipleSelection: true
        ) { result in
            if let urls = try? result.get() { session.addProjectFolders(urls) }
        }
    }
}
