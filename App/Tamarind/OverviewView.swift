import SwiftUI
import TamarindApp
import TamarindCore

struct OverviewView: View {
    let session: CleanupSession
    let show: (TargetSection) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 8) {
                    figure("Free space", session.freeBytes?.sizeText ?? "–")
                    figure("Can be cleaned", session.cleanableText)
                }
                if session.phase == .scanning {
                    ProgressView("Scanning…").frame(maxWidth: .infinity).padding(40)
                } else if !session.items.isEmpty {
                    TitledSection(title: "Largest items") {
                        VStack(spacing: 6) {
                            ForEach(session.items.prefix(6), id: \.target.id) { row($0) }
                        }
                    }
                }
            }
            .padding(20)
        }
    }

    private func figure(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).foregroundStyle(.secondary)
            Text(verbatim: value).font(.largeTitle.bold()).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
        .tile()
    }

    private func row(_ item: PlannedCleanup) -> some View {
        HStack {
            TargetLabel(target: item.target, bytes: item.usage.allocatedBytes) { EmptyView() }
            Button("Show") {
                if let section = TargetSection.allCases.first(where: { $0.contains(item.target) }) { show(section) }
            }
        }
        .tile()
    }
}
