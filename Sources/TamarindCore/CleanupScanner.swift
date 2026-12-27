import Foundation

/// Collects targets from every provider and measures the ones that exist.
public final class CleanupScanner: Sendable {
    private enum Outcome: Sendable {
        case item(ScanItem)
        case issue(ScanIssue)
        case absent
    }

    private let providers: [any CleanupProvider]
    private let fileSystem: any FileSystem
    private let maxConcurrentMeasurements: Int

    public init(
        providers: [any CleanupProvider],
        fileSystem: any FileSystem,
        maxConcurrentMeasurements: Int = 4
    ) {
        self.providers = providers
        self.fileSystem = fileSystem
        self.maxConcurrentMeasurements = max(1, maxConcurrentMeasurements)
    }

    /// One failing provider or target becomes an issue and never stops the others.
    /// Throws only `CancellationError`.
    public func scan() async throws -> ScanReport {
        var targets: [CleanupTarget] = []
        var issues: [ScanIssue] = []

        for provider in providers {
            try Task.checkCancellation()
            do {
                targets += try await provider.targets()
            } catch {
                issues.append(ScanIssue(source: provider.id, message: String(describing: error)))
            }
        }

        // Overlapping project folders can propose the same target twice.
        var seen: Set<CleanupTarget.ID> = []
        targets.removeAll { !seen.insert($0.id).inserted }

        var items: [ScanItem] = []
        try await withThrowingTaskGroup(of: Outcome.self) { group in
            var pending = targets.makeIterator()
            for _ in 0..<maxConcurrentMeasurements {
                guard let target = pending.next() else { break }
                group.addTask { try self.measure(target) }
            }
            while let outcome = try await group.next() {
                switch outcome {
                case .item(let item): items.append(item)
                case .issue(let issue): issues.append(issue)
                case .absent: break
                }
                if let target = pending.next() {
                    group.addTask { try self.measure(target) }
                }
            }
        }
        try Task.checkCancellation()

        return ScanReport(
            items: items.sorted {
                ($1.usage.allocatedBytes, $0.target.id) < ($0.usage.allocatedBytes, $1.target.id)
            },
            issues: issues.sorted { $0.source < $1.source }
        )
    }

    private func measure(_ target: CleanupTarget) throws -> Outcome {
        try Task.checkCancellation()
        let url: URL
        switch target.location {
        case .directory(let directory):
            url = directory
        case .docker(let resource):
            return .item(ScanItem(target: target, usage: DiskUsage(allocatedBytes: resource.bytes)))
        }
        do {
            switch try fileSystem.kind(at: url) {
            case nil:
                return .absent
            case .directory:
                let usage = try fileSystem.diskUsage(of: url)
                // An already empty cache is not worth showing.
                if usage == DiskUsage(allocatedBytes: 0) { return .absent }
                return .item(ScanItem(target: target, usage: usage))
            case .symbolicLink:
                return .issue(ScanIssue(source: target.id, message: "Skipped: location is a symbolic link"))
            case .file, .other:
                return .issue(ScanIssue(source: target.id, message: "Skipped: location is not a directory"))
            }
        } catch let error as CancellationError {
            throw error
        } catch {
            return .issue(ScanIssue(source: target.id, message: String(describing: error)))
        }
    }
}
