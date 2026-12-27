import Foundation
import TamarindCore

public enum DockerError: Error, Equatable, CustomStringConvertible {
    case notRunning
    case requestFailed(String)
    case notRemovable(DockerResourceKind)

    public var description: String {
        switch self {
        case .notRunning: "Docker is not running"
        case .requestFailed(let message): "Docker: \(message)"
        case .notRemovable(let kind): "Docker \(kind.rawValue) are never removed"
        }
    }
}

/// Talks to the engine through its local socket. The `docker` command would follow the active context,
/// which can be a remote server.
public final class LocalDockerEngine: DockerEngine {
    private struct Usage: Decodable {
        struct Image: Decodable { let Id: String; let Size: Int64; let SharedSize: Int64 }
        struct Container: Decodable { let Id: String; let ImageID: String; let State: String; let SizeRw: Int64? }
        struct Volume: Decodable {
            struct Usage: Decodable { let Size: Int64 }
            let Name: String
            let UsageData: Usage?
        }
        struct BuildRecord: Decodable { let ID: String; let Size: Int64; let InUse: Bool; let Shared: Bool }

        let Images: [Image]?
        let Containers: [Container]?
        let Volumes: [Volume]?
        let BuildCache: [BuildRecord]?
    }

    private struct Pruned: Decodable { let SpaceReclaimed: Int64 }
    private struct Failure: Decodable { let message: String }

    /// Oldest version that current engines still accept.
    private static let api = "http://localhost/v1.44"
    private static let removableStates: Set<String> = ["created", "exited", "dead"]

    private let sockets: [URL]

    public init(sockets: [URL]) {
        self.sockets = sockets
    }

    /// Docker Desktop, OrbStack, Colima and the shared default.
    public static func defaultSockets(home: URL) -> [URL] {
        [".docker/run/docker.sock", ".orbstack/run/docker.sock", ".colima/default/docker.sock"]
            .map { home.appending(path: $0) } + [URL(filePath: "/var/run/docker.sock")]
    }

    public func resources() async throws -> [DockerResource] {
        guard let socket = try await runningSocket() else { return [] }
        let usage: Usage = try await request("GET", "/system/df", socket: socket)
        let containers = usage.Containers ?? []
        let usedImages = Set(containers.map(\.ImageID))
        let images = (usage.Images ?? []).filter { !usedImages.contains($0.Id) }
        let stopped = containers.filter { Self.removableStates.contains($0.State) }
        let records = (usage.BuildCache ?? []).filter { !$0.InUse }
        let volumes = usage.Volumes ?? []

        return [
            DockerResource(
                kind: .buildCache, itemIDs: Set(records.map(\.ID)),
                bytes: records.lazy.filter { !$0.Shared }.reduce(0) { $0 + $1.Size }),
            DockerResource(
                kind: .unusedImages, itemIDs: Set(images.map(\.Id)),
                bytes: images.reduce(0) { $0 + $1.Size - max(0, $1.SharedSize) }),
            DockerResource(
                kind: .stoppedContainers, itemIDs: Set(stopped.map(\.Id)),
                bytes: stopped.reduce(0) { $0 + ($1.SizeRw ?? 0) }),
            DockerResource(
                kind: .volumes, itemIDs: Set(volumes.map(\.Name)),
                bytes: volumes.reduce(0) { $0 + max(0, $1.UsageData?.Size ?? 0) }),
        ]
    }

    public func remove(_ resource: DockerResource) async throws -> RemovalResult {
        guard let socket = try await runningSocket() else { throw DockerError.notRunning }
        switch resource.kind {
        case .buildCache:
            let pruned: Pruned = try await request("POST", "/build/prune?all=true", socket: socket)
            return RemovalResult(freedBytes: pruned.SpaceReclaimed)
        case .unusedImages:
            // {"dangling":["false"]}: every image without a container, not only untagged ones.
            let query = "filters=%7B%22dangling%22%3A%5B%22false%22%5D%7D"
            let pruned: Pruned = try await request("POST", "/images/prune?\(query)", socket: socket)
            return RemovalResult(freedBytes: pruned.SpaceReclaimed)
        case .stoppedContainers:
            return await removeContainers(resource, socket: socket)
        case .volumes:
            throw DockerError.notRemovable(.volumes)
        }
    }

    /// One by one and without force, so a container started in the meantime survives.
    private func removeContainers(_ resource: DockerResource, socket: URL) async -> RemovalResult {
        var failures: [String] = []
        for id in resource.itemIDs.sorted() {
            do {
                _ = try await send("DELETE", "/containers/\(id)?force=false&v=false", socket: socket)
            } catch {
                failures.append(String(describing: error))
            }
        }
        return RemovalResult(
            freedBytes: failures.isEmpty ? resource.bytes : 0,
            failedEntries: failures.count,
            firstFailure: failures.first
        )
    }

    private func runningSocket() async throws -> URL? {
        let existing = sockets.filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
        for socket in existing where (try? await send("GET", "/_ping", socket: socket)) != nil {
            return socket
        }
        if existing.isEmpty { return nil }
        throw DockerError.notRunning
    }

    private func request<Response: Decodable>(_ method: String, _ path: String, socket: URL) async throws -> Response {
        try JSONDecoder().decode(Response.self, from: try await send(method, path, socket: socket))
    }

    private func send(_ method: String, _ path: String, socket: URL) async throws -> Data {
        let result = try await ProcessLauncher.run(
            "/usr/bin/curl",
            // -q ignores the user's curl configuration, which could add a proxy.
            ["-q", "--silent", "--show-error", "--globoff", "--noproxy", "*",
             "--unix-socket", socket.path(percentEncoded: false),
             "--request", method, "--write-out", "\n%{http_code}", Self.api + path],
            environment: ["PATH": "/usr/bin:/bin"],
            timeout: path == "/_ping" ? 5 : 600
        )
        guard result.exitCode == 0, let separator = result.output.lastIndex(of: UInt8(ascii: "\n")) else {
            throw DockerError.requestFailed(result.errorText)
        }
        let body = Data(result.output[..<separator])
        let status = Int(String(decoding: result.output[result.output.index(after: separator)...], as: UTF8.self)) ?? 0
        guard (200..<300).contains(status) else {
            let message = (try? JSONDecoder().decode(Failure.self, from: body))?.message
            throw DockerError.requestFailed(message ?? "status \(status)")
        }
        return body
    }
}
