import Foundation
import Testing
import TamarindCore

private struct Failure: Error {}

private struct StubProvider: CleanupProvider {
    let id: String
    var result: Result<[CleanupTarget], Failure>
    func targets() throws -> [CleanupTarget] { try result.get() }
}

private struct StubFileSystem: FileSystem {
    var kinds: [String: FileKind] = [:]
    var sizes: [String: Int64] = [:]

    func kind(at url: URL) -> FileKind? { kinds[url.lastPathComponent] }
    func diskUsage(of url: URL) throws -> DiskUsage {
        guard let size = sizes[url.lastPathComponent] else { throw Failure() }
        return DiskUsage(allocatedBytes: size)
    }
    func entries(of url: URL) -> [DirectoryEntry] { [] }
    func identity(of url: URL) throws -> FileIdentity { throw Failure() }
    func resolvedPath(of url: URL) -> String { url.path }
}

private func target(_ id: String, risk: RiskLevel = .low) -> CleanupTarget {
    CleanupTarget(id: id, name: id, url: URL(filePath: "/x/\(id)"), category: .packageCache, risk: risk)
}

struct CleanupScannerTests {
    @Test func measuresExistingTargetsLargestFirst() async throws {
        let targets = (1...20).map { target("t\($0)", risk: $0 > 18 ? .high : .low) }
        let fileSystem = StubFileSystem(
            kinds: Dictionary(uniqueKeysWithValues: targets.map { ($0.id, .directory) }),
            sizes: Dictionary(uniqueKeysWithValues: (1...20).map { ("t\($0)", Int64($0)) })
        )
        let provider = StubProvider(id: "p", result: .success(targets + [target("absent")]))
        let report = try await CleanupScanner(providers: [provider], fileSystem: fileSystem).scan()

        #expect(report.items.map(\.usage.allocatedBytes) == (1...20).reversed().map(Int64.init))
        #expect(report.totalBytes(risk: .high) == 39)
        #expect(report.totalBytes(risk: .low) == 171)
        #expect(report.issues.isEmpty)
    }

    @Test func failuresBecomeIssuesWithoutStoppingTheScan() async throws {
        let fileSystem = StubFileSystem(
            kinds: ["good": .directory, "broken": .directory, "link": .symbolicLink, "file": .file],
            sizes: ["good": 5, "link": 99]
        )
        let providers = [
            StubProvider(id: "bad-provider", result: .failure(Failure())),
            StubProvider(id: "p", result: .success(["broken", "file", "good", "link"].map { target($0) })),
        ]
        let report = try await CleanupScanner(providers: providers, fileSystem: fileSystem).scan()

        #expect(report.items.map(\.target.id) == ["good"])
        #expect(report.issues.map(\.source) == ["bad-provider", "broken", "file", "link"])
    }

    @Test func cancellationStopsTheScan() async {
        let scanner = CleanupScanner(
            providers: [StubProvider(id: "p", result: .success([target("a")]))],
            fileSystem: StubFileSystem()
        )
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await scanner.scan()
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
