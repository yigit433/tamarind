import SwiftUI
import TamarindApp
import TamarindCore

struct TargetList: View {
    let session: CleanupSession
    let section: TargetSection
    let items: [PlannedCleanup]
    @Binding var showsForgottenOnly: Bool
    let addFolder: () -> Void

    private var rejected: [RejectedCleanup] {
        (session.overview?.plan.rejected ?? []).filter { section.contains($0.target) }
    }

    private var issues: [ScanIssue] {
        (session.overview?.report.issues ?? []).filter { section.contains($0) }
    }

    var body: some View {
        if section == .projects, session.projectFolders.isEmpty {
            ContentUnavailableView {
                Label("Choose the folders that hold your projects.", systemImage: "folder")
            } actions: {
                Button("Add Project Folder…", action: addFolder).buttonStyle(.borderedProminent)
            }
        } else if section == .docker, !issues.isEmpty {
            ContentUnavailableView {
                Label("Docker is not running", systemImage: "shippingbox")
            } description: {
                Text("Start Docker, then scan again.")
            } actions: {
                Button("Scan Again", action: session.scan)
            }
        } else if section == .projects {
            projects
        } else if items.isEmpty, rejected.isEmpty, issues.isEmpty {
            ContentUnavailableView("Nothing to clean here", systemImage: "checkmark.circle")
        } else {
            list
        }
    }

    private var projects: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Filter", selection: $showsForgottenOnly) {
                    Text("All").tag(false)
                    Text("Untouched for 90 days").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                if showsForgottenOnly, !items.isEmpty { selectionButton }
            }
            .padding(12)
            Divider()
            if items.isEmpty, showsForgottenOnly {
                ContentUnavailableView("No forgotten projects", systemImage: "checkmark.circle")
            } else if items.isEmpty, rejected.isEmpty, issues.isEmpty {
                ContentUnavailableView("Nothing to clean here", systemImage: "checkmark.circle")
            } else {
                list
            }
        }
    }

    private var selectionButton: some View {
        let ids = Set(items.map(\.target.id))
        let isAllSelected = ids.isSubset(of: session.selection)
        return Button(isAllSelected ? "Deselect All" : "Select All") {
            session.setSelected(!isAllSelected, ids: ids)
        }
    }

    private var list: some View {
        List {
            ForEach(items, id: \.target.id) { TargetRow(item: $0, session: session) }
            if !showsForgottenOnly, !rejected.isEmpty || !issues.isEmpty {
                Section("Shown only") {
                    ForEach(rejected, id: \.target.id) { RejectedRow(rejected: $0) }
                    ForEach(issues, id: \.source) { issue in
                        Text(verbatim: "\(issue.source): \(issue.message)").foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

private struct TargetRow: View {
    let item: PlannedCleanup
    let session: CleanupSession

    var body: some View {
        Toggle(isOn: Binding(
            get: { session.selection.contains(item.target.id) },
            set: { session.setSelected($0, id: item.target.id) }
        )) {
            TargetLabel(target: item.target, bytes: item.usage.allocatedBytes) {
                note
                if let lastActivity = item.target.lastActivity, !item.isRecentlyActive {
                    Text("Last changed \(lastActivity.formatted(.relative(presentation: .named)))")
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .toggleStyle(.checkbox)
    }

    @ViewBuilder
    private var note: some View {
        if !item.inUseBy.isEmpty {
            Text("In use: \(item.inUseBy.sorted().formatted(.list(type: .and)))")
        } else if item.isRecentlyActive {
            Text("The project changed in the last 14 days")
        } else if item.target.requiresExplicitChoice {
            Text("May hold data that exists nowhere else")
        }
    }
}

private struct RejectedRow: View {
    let rejected: RejectedCleanup

    var body: some View {
        TargetLabel(target: rejected.target, bytes: rejected.usage.allocatedBytes) { Text(rejected.reason.title) }
            .foregroundStyle(.secondary)
            .help(rejected.reason.technicalDetail ?? "")
    }
}

struct TargetLabel<Note: View>: View {
    let target: CleanupTarget
    let bytes: Int64?
    @ViewBuilder let note: Note

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(target.title)
                if let detail = target.detail {
                    Text(verbatim: detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(detail)
                }
                note.font(.caption).foregroundStyle(.orange)
            }
            Spacer()
            if let bytes { Text(verbatim: bytes.sizeText).monospacedDigit() }
        }
        .padding(.vertical, 2)
    }
}
