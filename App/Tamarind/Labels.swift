import SwiftUI
import TamarindApp
import TamarindCore

extension Int64 {
    var sizeText: String { formatted(.byteCount(style: .file)) }
}

extension CleanupTarget {
    /// Names come from the cleaners in English and are looked up in the string catalog.
    var title: LocalizedStringKey { LocalizedStringKey(name) }

    /// Path for directories, with the home folder shortened.
    var detail: String? {
        url.map { ($0.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath }
    }
}

extension RejectionReason {
    var title: LocalizedStringKey {
        switch self {
        case .riskNotAllowed(.high): "May hold data that cannot be recreated"
        case .riskNotAllowed: "Not cleaned in this version"
        case .methodNotAllowed: "Cannot be cleaned safely"
        case .unknownLocation: "Not at its usual location"
        case .protectedLocation: "Protected folder"
        case .symbolicLink: "Leads to another folder"
        case .notADirectory: "Folder not found"
        case .gitRepository: "Is a Git repository"
        case .notAProject: "No matching project found"
        case .trackedByGit: "Contains files tracked by Git"
        case .notIgnoredByGit: "Not ignored by Git"
        case .changedSinceScan: "Changed since the scan"
        case .unreadable: "Could not be checked"
        }
    }

    var technicalDetail: String? {
        if case .unreadable(let message) = self { message } else { nil }
    }
}

extension CleanupResult.Status {
    var title: LocalizedStringKey {
        switch self {
        case .cleaned: "Cleaned"
        case .movedToTrash: "Moved to Trash"
        case .partial: "Partly cleaned"
        case .skipped: "Skipped"
        case .cancelled: "Stopped"
        case .failed: "Failed"
        }
    }

    var symbol: String {
        switch self {
        case .cleaned: "checkmark.circle.fill"
        case .movedToTrash: "trash.circle.fill"
        case .partial, .failed: "exclamationmark.triangle.fill"
        case .skipped, .cancelled: "minus.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .cleaned, .movedToTrash: .green
        case .partial, .failed: .orange
        case .skipped, .cancelled: .secondary
        }
    }

    var technicalDetail: String? {
        switch self {
        case .partial(let message), .failed(let message): message
        case .skipped(let reason): reason.technicalDetail
        case .cleaned, .movedToTrash, .cancelled: nil
        }
    }
}

enum TargetSection: CaseIterable, Identifiable {
    case caches, projects, docker

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .projects: "Projects"
        case .caches: "Caches"
        case .docker: "Docker"
        }
    }

    /// Scan problems name the provider or the target they come from.
    func contains(_ issue: ScanIssue) -> Bool {
        if issue.source.hasPrefix("docker") { return self == .docker }
        if issue.source.hasPrefix("project") { return self == .projects }
        return self == .caches
    }

    func contains(_ target: CleanupTarget) -> Bool {
        switch target.category {
        case .projectOutput: self == .projects
        case .docker: self == .docker
        case .packageCache, .buildCache, .developerTool, .userData: self == .caches
        }
    }
}

extension Optional where Wrapped == CleanupOutcome {
    var title: LocalizedStringKey {
        switch self {
        case .cleaned: "Cleaned"
        case .movedToTrash: "Moved to Trash"
        case .partial: "Partly cleaned"
        case .failed: "Failed"
        case nil: "Did not finish"
        }
    }
}

extension CleanupSession {
    var cleanableText: String {
        switch phase {
        case .scanning: "…"
        case .cleaning(let completed, let total): "\(completed)/\(total)"
        case .idle, .ready, .finished: overview == nil ? "–" : cleanableBytes.sizeText
        }
    }
}
