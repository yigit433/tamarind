import SwiftUI
import TamarindApp
import TamarindCore

struct HistoryView: View {
    let session: CleanupSession

    var body: some View {
        Group {
            if session.history.isEmpty {
                ContentUnavailableView("Nothing has been cleaned yet", systemImage: "clock")
            } else {
                List(session.history) { row($0) }
            }
        }
        .task { await session.loadHistory() }
    }

    private func row(_ entry: CleanupHistoryEntry) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(entry.name))
                Text(verbatim: (entry.path as NSString).abbreviatingWithTildeInPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.outcome.title).foregroundStyle(.secondary)
                    if entry.freedBytes > 0 { Text(verbatim: entry.freedBytes.sizeText).monospacedDigit() }
                }
                Text(entry.date, format: .dateTime.day().month().year().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .help(entry.message ?? entry.path)
    }
}
