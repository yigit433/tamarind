import Foundation
import Testing
import TamarindCleaners
import TamarindCore
import TamarindSystem

struct DockerPlanTests {
    private let home: TemporaryHome
    private let cache = DockerResource(kind: .buildCache, itemIDs: ["b1"], bytes: 100)
    private let images = DockerResource(kind: .unusedImages, itemIDs: ["i1", "i2"], bytes: 200)
    private let containers = DockerResource(kind: .stoppedContainers, itemIDs: ["c1"], bytes: 5)
    private let volumes = DockerResource(kind: .volumes, itemIDs: ["db"], bytes: 900)

    init() throws { home = try TemporaryHome() }

    @Test func onlyBuildCacheIsPreselectedAndVolumesAreNeverCleanable() async throws {
        let plan = try await home.plan(docker: StubDocker([cache, images, containers, volumes]))
        #expect(plan.items.count == 3)
        #expect(plan.defaultSelection == ["docker:build cache"])
        #expect(plan.rejected.map(\.target.id) == ["docker:volumes"])
        #expect(plan.rejected.map(\.reason) == [.riskNotAllowed(.high)])
    }

    @Test func skipsAResourceThatGainedItemsAfterPlanning() async throws {
        let docker = StubDocker([cache, images])
        let plan = try await home.plan(docker: docker)
        docker.replace(with: [cache, DockerResource(kind: .unusedImages, itemIDs: ["i1", "i2", "new"], bytes: 300)])
        let results = await (try home.executor(docker: docker))
            .execute(plan, selection: ["docker:build cache", "docker:unused images"])
        #expect(results.map(\.status) == [.skipped(.changedSinceScan), .cleaned])
        #expect(docker.removed == [.buildCache])
    }
}

/// Runs the real client against a fake engine on a private socket.
final class LocalDockerEngineTests {
    private static let server = """
        import http.server, json, os, socketserver, sys
        path = sys.argv[1]
        class Handler(http.server.BaseHTTPRequestHandler):
            def reply(self, status, body):
                data = json.dumps(body).encode()
                self.send_response(status); self.send_header("Content-Length", str(len(data)))
                self.end_headers(); self.wfile.write(data)
            def handle_any(self):
                with open(path + ".log", "a") as log: log.write(self.command + " " + self.path + "\\n")
                if self.path.endswith("/_ping"): self.reply(200, "OK")
                elif self.path.endswith("/system/df"): self.reply(200, {
                    "Images": [{"Id": "used", "Size": 50, "SharedSize": 10}, {"Id": "free", "Size": 70, "SharedSize": 20}],
                    "Containers": [
                        {"Id": "up", "ImageID": "used", "State": "running", "SizeRw": 9},
                        {"Id": "paused", "ImageID": "used", "State": "paused"},
                        {"Id": "gone", "ImageID": "used", "State": "exited", "SizeRw": 3},
                        {"Id": "restarted", "ImageID": "used", "State": "exited"}],
                    "Volumes": [{"Name": "db", "UsageData": {"Size": 900, "RefCount": 0}}, {"Name": "x", "UsageData": None}],
                    "BuildCache": [
                        {"ID": "b1", "Size": 30, "InUse": False, "Shared": False},
                        {"ID": "b2", "Size": 40, "InUse": True, "Shared": False}]})
                elif "prune" in self.path: self.reply(200, {"SpaceReclaimed": 1234})
                elif "/containers/gone" in self.path: self.reply(200, None)
                else: self.reply(409, {"message": "container is running"})
            do_GET = do_POST = do_DELETE = handle_any
            def address_string(self): return "local"
            def log_message(self, *args): pass
        class Server(socketserver.ThreadingMixIn, socketserver.UnixStreamServer): daemon_threads = True
        Server(path, Handler).serve_forever()
        """

    private let socket = FileManager.default.temporaryDirectory.appending(path: "td-\(UUID().uuidString.prefix(8))")
    private var process: Process?

    deinit {
        process?.terminate()
        try? FileManager.default.removeItem(at: socket)
        try? FileManager.default.removeItem(atPath: socket.path + ".log")
    }

    private func startEngine() async throws -> LocalDockerEngine {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/python3")
        process.arguments = ["-c", Self.server, socket.path]
        try process.run()
        self.process = process
        let engine = LocalDockerEngine(sockets: [socket])
        for _ in 0..<100 {
            if (try? await engine.resources())?.isEmpty == false { return engine }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw DockerError.notRunning
    }

    private func requests() throws -> [String] {
        try String(contentsOfFile: socket.path + ".log", encoding: .utf8).split(separator: "\n").map(String.init)
            .filter { !$0.hasPrefix("GET") }
    }

    @Test func readsUsageAndSendsOnlyTheExpectedRemovals() async throws {
        let engine = try await startEngine()
        let resources = try await engine.resources()
        #expect(resources == [
            DockerResource(kind: .buildCache, itemIDs: ["b1"], bytes: 30),
            DockerResource(kind: .unusedImages, itemIDs: ["free"], bytes: 50),
            DockerResource(kind: .stoppedContainers, itemIDs: ["gone", "restarted"], bytes: 3),
            DockerResource(kind: .volumes, itemIDs: ["db", "x"], bytes: 900),
        ])
        #expect(try requests().isEmpty)

        #expect(try await engine.remove(resources[0]).freedBytes == 1234)
        #expect(try await engine.remove(resources[1]).freedBytes == 1234)
        let containers = try await engine.remove(resources[2])
        #expect(containers.failedEntries == 1)
        #expect(containers.firstFailure == "Docker: container is running")
        await #expect(throws: DockerError.notRemovable(.volumes)) { try await engine.remove(resources[3]) }

        #expect(try requests() == [
            "POST /v1.44/build/prune?all=true",
            "POST /v1.44/images/prune?filters=%7B%22dangling%22%3A%5B%22false%22%5D%7D",
            "DELETE /v1.44/containers/gone?force=false&v=false",
            "DELETE /v1.44/containers/restarted?force=false&v=false",
        ])
    }

    @Test func stoppedEngineIsAnErrorAndMissingDockerIsNot() async throws {
        #expect(try await LocalDockerEngine(sockets: [socket]).resources().isEmpty)
        try Data().write(to: socket)
        await #expect(throws: DockerError.notRunning) {
            try await LocalDockerEngine(sockets: [self.socket]).resources()
        }
    }
}
