import Foundation
import Testing
import TamarindCleaners
import TamarindCore
import TamarindSystem

struct CleanupExecutorTests {
    private struct ReadOnlyHistory: CleanupHistory {
        struct Failure: Error {}
        func append(_ record: CleanupRecord) throws { throw Failure() }
        func records() -> [CleanupRecord] { [] }
    }

    private let home: TemporaryHome

    init() throws { home = try TemporaryHome() }

    private func records() throws -> [CleanupRecord] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try String(contentsOf: home.historyURL, encoding: .utf8).split(separator: "\n")
            .map { try decoder.decode(CleanupRecord.self, from: Data($0.utf8)) }
    }

    @Test func cleansOnlyTheSelectionAndRecordsIt() async throws {
        try home.write(".cargo/registry/src/crate/lib.rs", bytes: 100_000)
        try home.write("Library/Caches/pip/wheel")
        try home.write(".cache/huggingface/model")
        try home.write(".cargo/config.toml")
        let plan = try await home.plan()
        let expected = try #require(plan.items.first { $0.target.id == "cargo-registry" }).usage.allocatedBytes

        let results = await (try home.executor()).execute(plan, selection: ["cargo-registry", "huggingface"])

        #expect(results.map(\.targetID) == ["cargo-registry"])
        #expect(results.first?.status == .cleaned)
        #expect(results.first?.freedBytes == expected)
        #expect(home.exists(".cargo/registry") && !home.exists(".cargo/registry/src"))
        #expect(home.exists("Library/Caches/pip/wheel"))
        #expect(home.exists(".cache/huggingface/model"))
        #expect(home.exists(".cargo/config.toml"))

        let records = try records()
        #expect(records.map(\.phase) == [.started, .finished])
        #expect(records.last?.freedBytes == expected)
        #expect(Set(records.map(\.id)).count == 1)
    }

    @Test func emptySelectionTouchesNothing() async throws {
        try home.write("Library/Caches/pip/wheel")
        let results = await (try home.executor()).execute(try await home.plan(), selection: [])
        #expect(results.isEmpty)
        #expect(home.exists("Library/Caches/pip/wheel"))
        #expect(!home.exists("Library/Application Support/Tamarind"))
    }

    @Test func runningToolIsNotSelectedByDefault() async throws {
        try home.write(".cargo/registry/a")
        try home.write("Library/Caches/pip/wheel")
        let plan = try await home.plan(running: ["cargo", "Finder"])
        #expect(plan.items.first { $0.target.id == "cargo-registry" }?.inUseBy == ["cargo"])
        #expect(plan.defaultSelection == ["pip"])
    }

    @Test func customLocationsAreShownButNeverCleaned() async throws {
        try home.write("Projects/work.txt")
        let projects = home.url.appending(path: "Projects").path
        let plan = try await home.plan(variables: ["YARN_CACHE_FOLDER": projects, "GOCACHE": projects])
        #expect(plan.items.isEmpty)
        #expect(plan.rejected.map(\.reason) == [.unknownLocation, .unknownLocation])
    }

    @Test func skipsTargetsChangedAfterPlanning() async throws {
        try home.write("Library/Caches/pip/wheel")
        let plan = try await home.plan()
        try home.write("Library/Caches/pip/new")
        let results = await (try home.executor()).execute(plan, selection: ["pip"])
        #expect(results.map(\.status) == [.skipped(.changedSinceScan)])
        #expect(home.exists("Library/Caches/pip/wheel"))
    }

    @Test func skipsTargetsSwappedForALinkAfterPlanning() async throws {
        try home.write("Library/Caches/pip/wheel")
        try home.write("Documents/important")
        let plan = try await home.plan()
        try FileManager.default.removeItem(at: home.url.appending(path: "Library/Caches/pip"))
        try home.link("Library/Caches/pip", to: home.url.appending(path: "Documents"))
        let results = await (try home.executor()).execute(plan, selection: ["pip"])
        #expect(results.map(\.status) == [.skipped(.symbolicLink)])
        #expect(home.exists("Documents/important"))
    }

    @Test func deletesNothingWithoutHistory() async throws {
        try home.write("Library/Caches/pip/wheel")
        let executor = try await home.executor(history: ReadOnlyHistory())
        let results = await executor.execute(try await home.plan(), selection: ["pip"])
        guard case .failed = results.first?.status else { Issue.record("expected failure"); return }
        #expect(home.exists("Library/Caches/pip/wheel"))
    }

    @Test func cancelledTaskDeletesNothing() async throws {
        try home.write("Library/Caches/pip/wheel")
        let plan = try await home.plan()
        let executor = try await home.executor()
        let results = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await executor.execute(plan, selection: ["pip"])
        }.value
        #expect(results.map(\.status) == [.cancelled])
        #expect(home.exists("Library/Caches/pip/wheel"))
    }

    @Test func missingToolFallsBackToDirectRemoval() async throws {
        let module = try home.write("go/pkg/mod/example.com/m@v1/m.go").deletingLastPathComponent()
        #expect(chmod(module.path, 0o555) == 0)
        try home.write("go/bin/gopls")
        let plan = try await home.plan()
        #expect(plan.items.map(\.method) == [.removeContents])
        let results = await (try home.executor()).execute(plan, selection: ["go-mod"])
        #expect(results.map(\.status) == [.cleaned])
        #expect(!home.exists("go/pkg/mod/example.com"))
        #expect(home.exists("go/bin/gopls"))
        #expect(try records().allSatisfy { $0.method == "remove contents" })
    }

    @Test func toolCommandIsPinnedToTheTarget() async throws {
        try home.write("Library/Caches/go-build/00/a", bytes: 50_000)
        let script = """
            #!/bin/sh
            [ "$1 $2" = "clean -cache" ] && [ "$PWD" = "/" ] || exit 9
            /bin/rm -r "$GOCACHE/00"
            """
        try installTool("go", script: script)
        let tools = [home.url.appending(path: "tools").path]
        let executor = try await home.executor(searchPaths: tools)
        let results = await executor.execute(try await home.plan(searchPaths: tools), selection: ["go-build"])
        #expect(results.map(\.status) == [.cleaned])
        #expect(try #require(results.first).freedBytes >= 50_000)
        #expect(try records().last?.method == "go clean -cache")
    }

    @Test func failingToolIsReported() async throws {
        try home.write("Library/Caches/go-build/00/a")
        try installTool("go", script: "#!/bin/sh\necho broken >&2\nexit 3")
        let tools = [home.url.appending(path: "tools").path]
        let executor = try await home.executor(searchPaths: tools)
        let results = await executor.execute(try await home.plan(searchPaths: tools), selection: ["go-build"])
        #expect(results.map(\.status) == [.failed("go exited with 3: broken")])
        #expect(home.exists("Library/Caches/go-build/00/a"))
    }

    private static let uvPath = LocalCommandRunner
        .defaultSearchPaths(
            home: FileManager.default.homeDirectoryForCurrentUser,
            path: ProcessInfo.processInfo.environment["PATH"])
        .first { FileManager.default.isExecutableFile(atPath: $0 + "/uv") }

    @Test(.enabled(if: uvPath != nil, "uv is not installed"))
    func realUvCleansOnlyTheTemporaryCache() async throws {
        try home.write(".cache/uv/archive-v0/x/file", bytes: 50_000)
        // uv refuses to clean a folder without this marker.
        let tag = try home.write(".cache/uv/CACHEDIR.TAG")
        try Data("Signature: 8a477f597d28d172789f06886806bc55".utf8).write(to: tag)
        try home.write(".cache/other/file")
        let tools = [try #require(Self.uvPath), "/usr/bin", "/bin"]
        let executor = try await home.executor(searchPaths: tools)
        let results = await executor.execute(try await home.plan(searchPaths: tools), selection: ["uv"])
        #expect(results.map(\.status) == [.cleaned])
        #expect(!home.exists(".cache/uv/archive-v0"))
        #expect(home.exists(".cache/other/file"))
    }

    private func installTool(_ name: String, script: String) throws {
        let url = home.url.appending(path: "tools/\(name)")
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(script.utf8).write(to: url)
        #expect(chmod(url.path, 0o755) == 0)
    }
}
