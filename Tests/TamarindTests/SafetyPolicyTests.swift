import Foundation
import Testing
import TamarindCleaners
import TamarindCore
import TamarindSystem

struct SafetyPolicyTests {
    private let home: TemporaryHome

    init() throws { home = try TemporaryHome() }

    private func target(_ path: String, risk: RiskLevel = .low) -> CleanupTarget {
        CleanupTarget(
            id: "t", name: "t", url: home.url.appending(path: path, directoryHint: .isDirectory),
            category: .packageCache, risk: risk)
    }

    @Test func approvesKnownLowRiskCache() async throws {
        try home.write(".cargo/registry/a")
        #expect(try await home.cachePolicy().evaluate(target(".cargo/registry")) == .approved)
    }

    @Test(arguments: [RiskLevel.medium, .high])
    func rejectsHigherRisk(risk: RiskLevel) async throws {
        try home.write(".cargo/registry/a")
        #expect(try await home.cachePolicy().evaluate(target(".cargo/registry", risk: risk))
            == .rejected(.riskNotAllowed(risk)))
    }

    @Test(arguments: ["Projects", ".cargo", ".cargo/registry/src", ".cargo/registry/../../Documents"])
    func rejectsUnknownLocations(path: String) async throws {
        try home.write("Documents/a")
        try home.write("Projects/a")
        try home.write(".cargo/registry/src/a")
        #expect(try await home.cachePolicy().evaluate(target(path)) == .rejected(.unknownLocation))
    }

    @Test(arguments: ["", "Documents", "Library", "Library/Caches", ".ssh"])
    func protectedFoldersLoseEvenWhenAllowlisted(path: String) throws {
        try home.write(path + "/a")
        let target = target(path)
        let policy = CacheSafetyPolicy(
            home: home.url, allowedLocations: [try #require(target.url)], fileSystem: home.fileSystem)
        #expect(policy.evaluate(target) == .rejected(.protectedLocation))
    }

    @Test(arguments: ["/", "/Users", "/System/Library", "/usr/local"])
    func locationsOutsideHomeLoseEvenWhenAllowlisted(path: String) {
        let url = URL(filePath: path, directoryHint: .isDirectory)
        let target = CleanupTarget(id: "t", name: "t", url: url, category: .packageCache, risk: .low)
        let policy = CacheSafetyPolicy(home: home.url, allowedLocations: [url], fileSystem: home.fileSystem)
        #expect(policy.evaluate(target) == .rejected(.protectedLocation))
    }

    @Test func rejectsSymbolicLinksAtAndAboveTheTarget() async throws {
        try home.write("Documents/registry/a")
        try home.link(".cargo", to: home.url.appending(path: "Documents"))
        try home.link("Library/Caches/pip", to: home.url.appending(path: "Documents"))
        let policy = try await home.cachePolicy()
        #expect(policy.evaluate(target(".cargo/registry")) == .rejected(.symbolicLink))
        #expect(policy.evaluate(target("Library/Caches/pip")) == .rejected(.symbolicLink))
    }

    @Test func rejectsGitRepositoriesFilesAndMissingFolders() async throws {
        try home.write(".cargo/registry/.git/HEAD")
        try home.write("Library/Caches/pip")
        let policy = try await home.cachePolicy()
        #expect(policy.evaluate(target(".cargo/registry")) == .rejected(.gitRepository))
        #expect(policy.evaluate(target("Library/Caches/pip")) == .rejected(.notADirectory))
        #expect(policy.evaluate(target(".cargo/git")) == .rejected(.notADirectory))
    }
}
