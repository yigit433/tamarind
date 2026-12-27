import Foundation
import TamarindCore

public enum CleanerCatalog {
    public static func all(environment: ToolEnvironment) -> [any CleanupProvider] {
        [
            NodeCleaner(environment: environment),
            RustCleaner(environment: environment),
            GoCleaner(environment: environment),
            PythonCleaner(environment: environment),
            JVMCleaner(environment: environment),
            XcodeCleaner(environment: environment),
            HomebrewCleaner(environment: environment),
        ]
    }

    /// Locations the tools use out of the box. Folders set through variables are shown but never cleaned,
    /// because such a variable can point at anything.
    public static func defaultLocations(home: URL) async throws -> [URL] {
        var locations: [URL] = []
        for provider in all(environment: ToolEnvironment(home: home, variables: [:])) {
            locations += try await provider.targets().compactMap(\.url)
        }
        return locations
    }
}
