import SwiftUI
import TamarindApp
import TamarindCore

/// One group of targets with its own selection total and clean button.
struct CleanupView: View {
    let session: CleanupSession
    let section: TargetSection
    @State private var isConfirming = false
    @State private var isPickingFolder = false
    @State private var showsForgottenOnly = false

    /// Only what is on screen, so that a hidden item is never cleaned.
    private var items: [PlannedCleanup] {
        session.items.filter { section.contains($0.target) && (!showsForgottenOnly || $0.isForgotten) }
    }
    private var selected: [PlannedCleanup] { items.filter { session.selection.contains($0.target.id) } }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) { footer }
            .toolbar {
                if section == .projects {
                    Button("Add Project Folder…", systemImage: "folder.badge.plus") { isPickingFolder = true }
                        .disabled(session.isCleaning)
                }
            }
            .fileImporter(
                isPresented: $isPickingFolder, allowedContentTypes: [.folder], allowsMultipleSelection: true
            ) { result in
                if let urls = try? result.get() { session.addProjectFolders(urls) }
            }
            .confirmationDialog("Clean the selected items?", isPresented: $isConfirming) {
                Button("Clean", role: .destructive) { session.clean(Set(selected.map(\.target.id))) }
                Button("Cancel", role: .cancel) {}
            } message: {
                ConfirmationMessage(items: selected)
            }
    }

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .idle:
            ContentUnavailableView("Scan to see what can be cleaned.", systemImage: "magnifyingglass")
        case .scanning:
            ProgressView("Scanning…")
        case .ready:
            TargetList(
                session: session, section: section, items: items,
                showsForgottenOnly: $showsForgottenOnly, addFolder: { isPickingFolder = true }
            )
        case .cleaning(let completed, let total):
            ProgressView(value: Double(completed), total: Double(total)) { Text("Cleaning…") }
                .frame(maxWidth: 320)
        case .finished:
            ResultList(session: session)
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch session.phase {
        case .ready where !items.isEmpty:
            bar {
                Text("Selected: \(CleanupSession.bytes(selected).sizeText)").monospacedDigit()
                Spacer()
                Button("Clean…") { isConfirming = true }
                    .buttonStyle(.borderedProminent)
                    .disabled(selected.isEmpty)
            }
        case .cleaning:
            bar {
                Spacer()
                Button("Stop", action: session.stop)
            }
        case .finished:
            bar {
                Spacer()
                Button("Done", action: session.scan).keyboardShortcut(.defaultAction)
            }
        case .idle, .scanning, .ready:
            EmptyView()
        }
    }

    private func bar(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(content: content).controlSize(.large).padding(12).background(.bar)
    }
}

/// Says what happens to the selection, split by whether it can be undone.
private struct ConfirmationMessage: View {
    let items: [PlannedCleanup]

    /// Dialogs show a single `Text` reliably, but not a stack of them.
    var body: Text {
        let trash = items.filter { $0.method == .moveToTrash }
        let docker = items.filter { $0.method == .docker }
        let permanent = items.filter { $0.method != .moveToTrash && $0.method != .docker }
        var lines: [Text] = []
        if !permanent.isEmpty { lines.append(Text("Deleted permanently: \(size(permanent))")) }
        if !docker.isEmpty { lines.append(Text("Removed from Docker permanently: \(size(docker))")) }
        if !trash.isEmpty { lines.append(Text("Moved to Trash: \(size(trash))")) }
        return lines.dropFirst().reduce(lines.first ?? Text(verbatim: "")) { $0 + Text(verbatim: "\n") + $1 }
    }

    private func size(_ items: [PlannedCleanup]) -> String {
        CleanupSession.bytes(items).sizeText
    }
}
