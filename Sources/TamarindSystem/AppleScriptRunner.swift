import Foundation
import TamarindCore

/// Runs a script outside the app, so that a permission prompt does not freeze the interface.
enum AppleScriptRunner {
    static func run(_ script: String) async throws {
        let result = try await ProcessLauncher.run(
            "/usr/bin/osascript", ["-e", script], environment: ["PATH": "/usr/bin:/bin"], timeout: 120)
        guard result.exitCode != 0 else { return }
        // errAEEventNotPermitted: the user has not allowed controlling the other app.
        if result.errorText.contains("-1743") { throw ControlError.automationNeeded }
        throw ControlError.failed(result.errorText)
    }
}
