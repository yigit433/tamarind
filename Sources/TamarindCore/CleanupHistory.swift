import Foundation

public enum CleanupOutcome: String, Sendable, Codable {
    case cleaned
    case movedToTrash
    case partial
    case failed
}

public struct CleanupRecord: Sendable, Codable, Equatable {
    public enum Phase: String, Sendable, Codable {
        case started
        case finished
    }

    /// Shared by the two records of one cleanup.
    public let id: UUID
    public let date: Date
    public let phase: Phase
    public let targetID: String
    public let name: String
    public let path: String
    public let method: String
    /// The result, once finished.
    public let outcome: CleanupOutcome?
    public let freedBytes: Int64?
    public let message: String?

    public init(
        id: UUID, date: Date, phase: Phase, targetID: String, name: String, path: String, method: String,
        outcome: CleanupOutcome?, freedBytes: Int64?, message: String?
    ) {
        self.id = id
        self.date = date
        self.phase = phase
        self.targetID = targetID
        self.name = name
        self.path = path
        self.method = method
        self.outcome = outcome
        self.freedBytes = freedBytes
        self.message = message
    }
}

public protocol CleanupHistory: Sendable {
    func append(_ record: CleanupRecord) throws
    /// Oldest first.
    func records() throws -> [CleanupRecord]
}

/// One cleanup, put together from its records.
public struct CleanupHistoryEntry: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let date: Date
    public let name: String
    public let path: String
    /// `nil` when the cleanup never reported back, for example because the app was closed.
    public let outcome: CleanupOutcome?
    public let freedBytes: Int64
    public let message: String?

    /// Newest first.
    public static func entries(from records: [CleanupRecord]) -> [CleanupHistoryEntry] {
        var latest: [UUID: CleanupRecord] = [:]
        var order: [UUID] = []
        for record in records {
            if latest.updateValue(record, forKey: record.id) == nil { order.append(record.id) }
        }
        return order.reversed().compactMap { latest[$0] }.map {
            CleanupHistoryEntry(
                id: $0.id, date: $0.date, name: $0.name, path: $0.path,
                outcome: $0.outcome, freedBytes: $0.freedBytes ?? 0, message: $0.message)
        }
    }
}
