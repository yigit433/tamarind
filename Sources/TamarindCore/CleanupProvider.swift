/// Knows where one tool family keeps its files. Providers only propose targets.
public protocol CleanupProvider: Sendable {
    var id: String { get }
    func targets() async throws -> [CleanupTarget]
}
