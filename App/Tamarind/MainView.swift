import SwiftUI
import TamarindApp

enum Page: Hashable {
    case overview
    case cleanup(TargetSection)
    case controls
    case history

    var title: LocalizedStringKey {
        switch self {
        case .overview: "Overview"
        case .cleanup(let section): section.title
        case .controls: "Controls"
        case .history: "History"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "gauge.with.dots.needle.50percent"
        case .cleanup(.caches): "archivebox"
        case .cleanup(.projects): "folder"
        case .cleanup(.docker): "shippingbox"
        case .controls: "switch.2"
        case .history: "clock"
        }
    }
}

struct MainView: View {
    let session: CleanupSession
    let controls: ControlPanel
    @State private var page: Page? = .overview

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                row(.overview)
                Section("Cleanup") {
                    ForEach(TargetSection.allCases.map(Page.cleanup), id: \.self) { row($0) }
                    row(.history)
                }
                Section(content: { row(.controls) }, header: { Text(verbatim: "Mac") })
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
        } detail: {
            detail
                .navigationTitle(Text((page ?? .overview).title))
                .toolbar {
                    Button("Scan", systemImage: "arrow.clockwise", action: session.scan)
                        .disabled(session.isCleaning || session.phase == .scanning)
                }
        }
        .frame(minWidth: 760, minHeight: 480)
        .onAppear { if session.phase == .idle { session.scan() } }
    }

    @ViewBuilder
    private var detail: some View {
        switch page ?? .overview {
        case .overview: OverviewView(session: session, show: { page = .cleanup($0) })
        // A new identity per section, so that an open confirmation never carries over.
        case .cleanup(let section): CleanupView(session: session, section: section).id(section)
        case .controls: ControlsView(controls: controls)
        case .history: HistoryView(session: session)
        }
    }

    private func row(_ page: Page) -> some View {
        Label(page.title, systemImage: page.symbol).badge(badge(for: page)).tag(page)
    }

    private func badge(for page: Page) -> Text? {
        guard case .cleanup(let section) = page else { return nil }
        let bytes = CleanupSession.bytes(session.items.filter { section.contains($0.target) })
        return bytes > 0 ? Text(verbatim: bytes.sizeText) : nil
    }
}
