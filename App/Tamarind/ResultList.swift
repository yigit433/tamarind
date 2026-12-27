import SwiftUI
import TamarindApp

struct ResultList: View {
    let session: CleanupSession

    var body: some View {
        List {
            Section {
                LabeledContent("Space freed", value: session.freedBytes.sizeText)
                if session.trashedBytes > 0 {
                    LabeledContent {
                        Text(verbatim: session.trashedBytes.sizeText)
                    } label: {
                        Text("In the Trash")
                        Text("Empty the Trash to free this space.")
                    }
                }
            }
            .font(.headline)

            Section {
                ForEach(session.cleaned) { cleaned in
                    let status = cleaned.result.status
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: status.symbol).foregroundStyle(status.tint)
                        TargetLabel(target: cleaned.item.target, bytes: nil) {
                            if case .skipped(let reason) = status { Text(reason.title) }
                            if let detail = status.technicalDetail { Text(verbatim: detail) }
                        }
                        Text(status.title).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .monospacedDigit()
    }
}
