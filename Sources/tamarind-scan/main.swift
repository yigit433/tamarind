import Foundation
import TamarindApp
import TamarindCleaners
import TamarindCore

func column(_ text: String, _ width: Int) -> String {
    text.padding(toLength: max(width, text.count), withPad: " ", startingAt: 0)
}

/// Folders named after each `--projects`.
func projectRoots() -> [URL] {
    let arguments = CommandLine.arguments
    return arguments.indices.dropLast().filter { arguments[$0] == "--projects" }.map {
        URL(filePath: (arguments[$0 + 1] as NSString).expandingTildeInPath, directoryHint: .isDirectory)
            .standardizedFileURL
    }
}

let service = LocalCleanupService(environment: .current, path: ProcessInfo.processInfo.environment["PATH"])
let overview = try await service.overview(projectFolders: projectRoots())
let report = overview.report
let plan = overview.plan

for item in report.items {
    let size = item.usage.allocatedBytes.formatted(.byteCount(style: .file))
    let partial = item.usage.unreadableEntries > 0 ? "  (\(item.usage.unreadableEntries) unreadable)" : ""
    print(
        column(size, 10), column(item.target.risk.rawValue, 7), column(item.target.name, 24),
        item.target.location.description + partial
    )
}
print()
for risk in RiskLevel.allCases {
    print(column(risk.rawValue, 7), report.totalBytes(risk: risk).formatted(.byteCount(style: .file)))
}
for issue in report.issues {
    FileHandle.standardError.write(Data("warning: \(issue.source): \(issue.message)\n".utf8))
}

// Shows what a cleanup would do. This tool has no way to run one.
if CommandLine.arguments.contains("--plan") {
    print("\nPlan (nothing is deleted)")
    func label(_ target: CleanupTarget) -> String {
        column(target.name, 24) + (target.category == .projectOutput ? " \(target.location)" : "")
    }
    for item in plan.items {
        var notes: [String] = []
        if !item.inUseBy.isEmpty { notes.append("in use by \(item.inUseBy.sorted().joined(separator: ", "))") }
        if item.isRecentlyActive { notes.append("project changed recently") }
        if item.target.requiresExplicitChoice { notes.append("needs an explicit choice") }
        print(
            item.isSelectedByDefault ? "[x]" : "[ ]", label(item.target), item.method.summary,
            notes.isEmpty ? "" : "(\(notes.joined(separator: "; ")))"
        )
    }
    for item in plan.rejected {
        print(" - ", label(item.target), "rejected: \(item.reason)")
    }
}
