import Foundation
import Testing
import TamarindCleaners
import TamarindCore

struct CleanerTests {
    private let home = URL(filePath: "/Users/test", directoryHint: .isDirectory)

    private func paths(_ variables: [String: String] = [:]) async throws -> [String: String] {
        var result: [String: String] = [:]
        for provider in CleanerCatalog.all(environment: ToolEnvironment(home: home, variables: variables)) {
            for target in try await provider.targets() {
                #expect(result[target.id] == nil, "duplicate id \(target.id)")
                result[target.id] = try #require(target.url).standardizedFileURL.path
            }
        }
        return result
    }

    @Test func defaultsAreDistinctAndInsideHome() async throws {
        let paths = try await paths()
        #expect(paths.values.allSatisfy { $0.hasPrefix("/Users/test/") })
        for a in paths.values {
            #expect(!paths.values.contains { $0.hasPrefix(a + "/") }, "nested target under \(a)")
        }
        #expect(Set(paths.values).count == paths.count)
        #expect(paths["npm"] == "/Users/test/.npm/_cacache")
    }

    @Test func honoursAbsoluteOverridesOnly() async throws {
        let paths = try await paths(["CARGO_HOME": "/Volumes/dev/cargo", "GOCACHE": "off", "UV_CACHE_DIR": ""])
        #expect(paths["cargo-registry"] == "/Volumes/dev/cargo/registry")
        #expect(paths["go-build"] == "/Users/test/Library/Caches/go-build")
        #expect(paths["uv"] == "/Users/test/.cache/uv")
    }

    @Test func irreplaceableDataIsHighRisk() async throws {
        for provider in CleanerCatalog.all(environment: ToolEnvironment(home: home, variables: [:])) {
            for target in try await provider.targets() {
                #expect((target.category == .userData) == (target.risk == .high))
            }
        }
    }

    @Test func toolCommandsArePinnedToTheirTarget() async throws {
        let environment = ToolEnvironment(home: home, variables: ["GOCACHE": "/Volumes/dev/go"])
        for provider in CleanerCatalog.all(environment: environment) {
            for target in try await provider.targets() {
                guard case .command(let command) = target.method else { continue }
                #expect(command.environment.values.contains(try #require(target.url).path(percentEncoded: false)))
            }
        }
    }
}
