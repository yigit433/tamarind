import Foundation

struct ProcessOutput: Sendable {
    let exitCode: Int32
    let output: Data
    let errorOutput: Data

    var errorText: String {
        String(decoding: errorOutput.suffix(2_000), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Runs an executable without a shell, away from any project whose configuration could change what it does.
enum ProcessLauncher {
    static func run(
        _ executable: String, _ arguments: [String], environment: [String: String], timeout: TimeInterval
    ) async throws -> ProcessOutput {
        try Task.checkCancellation()
        let process = Process()
        let output = Pipe()
        let errorOutput = Pipe()
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        process.environment = environment
        process.currentDirectoryURL = URL(filePath: "/")
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = errorOutput
        // `waitUntilExit` relies on the calling thread's run loop and can hang in async code.
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try process.run()

        let watchdog = DispatchWorkItem { process.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
        defer { watchdog.cancel() }

        return await withTaskCancellationHandler {
            // Both pipes are drained at once; a full one would block the process.
            async let outputData = readAll(output.fileHandleForReading)
            async let errorData = readAll(errorOutput.fileHandleForReading)
            let (data, errors) = await (outputData, errorData)
            await wait(for: exited)
            return ProcessOutput(exitCode: process.terminationStatus, output: data, errorOutput: errors)
        } onCancel: {
            process.terminate()
        }
    }

    private static func wait(for semaphore: DispatchSemaphore) async {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                semaphore.wait()
                continuation.resume()
            }
        }
    }

    private static func readAll(_ handle: FileHandle) async -> Data {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async { continuation.resume(returning: handle.readDataToEndOfFile()) }
        }
    }
}
