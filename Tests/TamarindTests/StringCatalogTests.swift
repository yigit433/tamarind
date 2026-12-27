import Foundation
import Testing
import TamarindCleaners
import TamarindCore

struct StringCatalogTests {
    private struct Catalog: Decodable {
        struct Entry: Decodable { let localizations: [String: Localization] }
        struct Localization: Decodable { let stringUnit: Unit }
        struct Unit: Decodable { let value: String }
        let strings: [String: Entry]
    }

    private let catalog: Catalog

    init() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../App/Tamarind/Localizable.xcstrings").standardizedFileURL
        catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: file))
    }

    @Test func everyStringExistsInAllLanguages() {
        for (key, entry) in catalog.strings {
            #expect(Set(entry.localizations.keys) == ["en", "tr", "az", "es", "sq"], "\(key)")
            for (language, localization) in entry.localizations {
                let value = localization.stringUnit.value
                #expect(!value.isEmpty)
                #expect(value.contains("%@") == key.contains("%@"), "\(language): \(key)")
            }
        }
    }

    @Test func everyTargetNameIsTranslated() async throws {
        let environment = ToolEnvironment(home: URL(filePath: "/Users/test"), variables: [:])
        let resources = DockerResourceKind.allCases.map { DockerResource(kind: $0, itemIDs: ["x"], bytes: 1) }
        var names = ProjectCleaner.artifacts.map(\.name)
        for provider in CleanerCatalog.all(environment: environment) + [DockerCleaner(engine: StubDocker(resources))] {
            names += try await provider.targets().map(\.name)
        }
        for name in names { #expect(catalog.strings[name] != nil, "\(name)") }
    }
}
