public struct ScanItem: Sendable, Equatable {
    public let target: CleanupTarget
    public let usage: DiskUsage

    public init(target: CleanupTarget, usage: DiskUsage) {
        self.target = target
        self.usage = usage
    }
}

public struct ScanIssue: Sendable, Equatable {
    /// Identifier of the provider or target that could not be scanned.
    public let source: String
    public let message: String

    public init(source: String, message: String) {
        self.source = source
        self.message = message
    }
}

public struct ScanReport: Sendable, Equatable {
    /// Largest first.
    public let items: [ScanItem]
    public let issues: [ScanIssue]

    public init(items: [ScanItem], issues: [ScanIssue]) {
        self.items = items
        self.issues = issues
    }

    public func totalBytes(risk: RiskLevel) -> Int64 {
        items.lazy.filter { $0.target.risk == risk }.reduce(0) { $0 + $1.usage.allocatedBytes }
    }
}
