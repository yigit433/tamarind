import Foundation
import Testing
import TamarindCleaners
import TamarindCore
import TamarindSystem

struct ProjectTests {
    private let home: TemporaryHome
    private var root: URL { home.url.appending(path: "code", directoryHint: .isDirectory) }

    init() throws { home = try TemporaryHome() }

    private func age(_ path: String, days: Double) throws {
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSinceNow: -days * 86_400)],
            ofItemAtPath: home.url.appending(path: path).path)
    }

    private func relative(_ target: CleanupTarget) -> String {
        String(target.location.description.dropFirst(root.path(percentEncoded: false).count).dropLast())
    }

    private func found() throws -> [String] {
        try ProjectCleaner(root: root, home: home.url, fileSystem: home.fileSystem).targets()
            .map(relative).sorted()
    }

    private func target(_ path: String, method: CleanupMethod = .moveToTrash) -> CleanupTarget {
        CleanupTarget(
            id: "t", name: "t", url: home.url.appending(path: path, directoryHint: .isDirectory),
            category: .projectOutput, risk: .medium, method: method)
    }

    private func verdict(_ target: CleanupTarget, roots: [URL]? = nil) async throws -> SafetyVerdict {
        await (try home.policy(roots: roots ?? [root], docker: StubDocker())).evaluate(target)
    }

    @Test func findsGeneratedFoldersOnlyNextToTheirProjectFile() throws {
        for path in [
            "web/package.json", "web/node_modules/a/package.json", "web/node_modules/a/node_modules/b/x",
            "web/.next/x", "web/dist/x", "web/packages/ui/package.json", "web/packages/ui/node_modules/x",
            "rust/Cargo.toml", "rust/target/x", "docs/target/x", "docs/dist/x", "orphan/node_modules/a/package.json",
            "ios/Podfile", "ios/Pods/x", "py/requirements.txt", "py/.venv/pyvenv.cfg",
            ".vscode/ext/package.json", ".vscode/ext/node_modules/x",
            "Tool.app/package.json", "Tool.app/node_modules/x",
        ] { try home.write("code/" + path) }
        try home.link("code/linked", to: root.appending(path: "web"))

        #expect(try found() == [
            "ios/Pods", "py/.venv", "rust/target", "web/.next", "web/dist", "web/node_modules",
            "web/packages/ui/node_modules",
        ])
    }

    @Test func approvesOnlyWithEvidence() async throws {
        try home.write("code/web/package.json")
        try home.write("code/web/node_modules/x")
        try home.write("code/py/setup.py")
        try home.write("code/py/.venv/notes.txt")
        try home.write("code/other/target/x")
        try home.write("code/web/src/x")
        #expect(try await verdict(target("code/web/node_modules")) == .approved)
        #expect(try await verdict(target("code/py/.venv")) == .rejected(.notAProject))
        #expect(try await verdict(target("code/other/target")) == .rejected(.notAProject))
        #expect(try await verdict(target("code/web/src")) == .rejected(.unknownLocation))
        #expect(try await verdict(target("code/web/node_modules", method: .removeContents))
            == .rejected(.methodNotAllowed))
    }

    @Test func rejectsFoldersOutsideTheChosenRoots() async throws {
        for project in ["elsewhere", "Library/App", "code/.vscode/ext"] {
            try home.write(project + "/package.json")
            try home.write(project + "/node_modules/x")
        }
        #expect(try await verdict(target("elsewhere/node_modules")) == .rejected(.unknownLocation))
        #expect(try await verdict(target("code/.vscode/ext/node_modules")) == .rejected(.unknownLocation))
        #expect(try await verdict(target("Library/App/node_modules"), roots: [home.url])
            == .rejected(.protectedLocation))
        #expect(try await verdict(target("elsewhere/node_modules"), roots: []) == .rejected(.unknownLocation))
    }

    @Test func rejectsLinkedFolders() async throws {
        try home.write("outside/node_modules/x")
        try home.write("outside/package.json")
        try home.write("code/web/package.json")
        try home.link("code/web/node_modules", to: home.url.appending(path: "outside/node_modules"))
        try home.link("code/alias", to: home.url.appending(path: "outside"))
        #expect(try await verdict(target("code/web/node_modules")) == .rejected(.symbolicLink))
        #expect(try await verdict(target("code/alias/node_modules")) == .rejected(.symbolicLink))
    }

    @Test func gitDecidesAboutTrackedAndAmbiguousFolders() async throws {
        for project in ["tracked", "ignored", "plain"] {
            try home.write("code/\(project)/package.json")
            try home.write("code/\(project)/dist/x")
            try home.write("code/\(project)/node_modules/x")
        }
        #expect(try await verdict(target("code/plain/dist")) == .rejected(.notIgnoredByGit))

        try home.git("init", "-q", "code")
        try Data("/ignored/dist/\n".utf8).write(to: root.appending(path: ".gitignore"))
        try home.git("-C", "code", "add", "tracked/dist/x", "tracked/node_modules/x")
        #expect(try await verdict(target("code/tracked/dist")) == .rejected(.trackedByGit))
        #expect(try await verdict(target("code/tracked/node_modules")) == .rejected(.trackedByGit))
        #expect(try await verdict(target("code/ignored/dist")) == .approved)
        #expect(try await verdict(target("code/plain/dist")) == .rejected(.notIgnoredByGit))
        #expect(try await verdict(target("code/plain/node_modules")) == .approved)
    }

    @Test(arguments: ["HEAD", "index"])
    func brokenRepositoryIsNotTouched(damaged: String) async throws {
        try home.write("code/web/package.json")
        try home.write("code/web/node_modules/x")
        try home.git("init", "-q", "code/web")
        try Data("garbage garbage garbage".utf8).write(to: root.appending(path: "web/.git/\(damaged)"))
        guard case .rejected(.unreadable) = try await verdict(target("code/web/node_modules")) else {
            Issue.record("expected an unreadable verdict"); return
        }
    }

    @Test func recentProjectsAreNotSelectedByDefault() async throws {
        for project in ["old", "new"] {
            try home.write("code/\(project)/package.json")
            try home.write("code/\(project)/src/deep/index.ts")
            try home.write("code/\(project)/node_modules/x")
            try age("code/\(project)/package.json", days: 40)
        }
        try age("code/old/src/deep/index.ts", days: 15)
        try age("code/new/src/deep/index.ts", days: 13)
        let plan = try await home.plan(roots: [root])
        #expect(plan.items.count == 2)
        #expect(plan.items.filter(\.isSelectedByDefault).map { relative($0.target) } == ["old/node_modules"])
    }

    @Test func onlyLongUntouchedProjectsAreForgotten() async throws {
        for (project, days) in [("old", 91.0), ("recent", 89.0)] {
            try home.write("code/\(project)/package.json")
            try home.write("code/\(project)/node_modules/x")
            try age("code/\(project)/package.json", days: days)
        }
        try home.write("Library/Caches/pip/wheel")
        let plan = try await home.plan(roots: [root])
        #expect(plan.items.count == 3)
        #expect(plan.items.filter(\.isForgotten).map { relative($0.target) } == ["old/node_modules"])
    }

    @Test func movesTheFolderToTheTrashAndRecordsWhere() async throws {
        try home.write("code/web/package.json")
        try home.write("code/web/node_modules/x")
        let nested = root.appending(path: "web", directoryHint: .isDirectory)
        let plan = try await home.plan(roots: [root, nested])
        #expect(plan.items.count == 1)
        let selection = Set(plan.items.map(\.target.id))
        let results = await (try home.executor(roots: [root])).execute(plan, selection: selection)

        guard case .movedToTrash(let place) = results.first?.status else {
            Issue.record("unexpected \(results)"); return
        }
        #expect(results.first?.freedBytes == 0)
        #expect(FileManager.default.fileExists(atPath: place.appending(path: "x").path))
        #expect(!home.exists("code/web/node_modules") && home.exists("code/web/package.json"))
        #expect(try String(contentsOf: home.historyURL, encoding: .utf8).contains("Moved to \(place.path)"))
    }

    @Test func refusesWhenGitStartsTrackingAfterPlanning() async throws {
        try home.write("code/web/package.json")
        try home.write("code/web/node_modules/x")
        try home.git("init", "-q", "code/web")
        let plan = try await home.plan(roots: [root])
        try home.git("-C", "code/web", "add", "node_modules/x")
        let results = await (try home.executor(roots: [root]))
            .execute(plan, selection: Set(plan.items.map(\.target.id)))
        #expect(results.map(\.status) == [.skipped(.trackedByGit)])
        #expect(home.exists("code/web/node_modules/x"))
    }
}
