import Foundation
import TamarindCore

/// Gradle, Maven and Android.
public final class JVMCleaner: CleanupProvider {
    public let id = "jvm"
    private let environment: ToolEnvironment

    public init(environment: ToolEnvironment) {
        self.environment = environment
    }

    public func targets() -> [CleanupTarget] {
        [
            CleanupTarget(
                id: "gradle",
                name: "Gradle caches",
                url: environment.directory("GRADLE_USER_HOME", default: ".gradle").appending(path: "caches", directoryHint: .isDirectory),
                category: .buildCache,
                risk: .low,
                processNames: ["java"]
            ),
            CleanupTarget(
                id: "maven",
                name: "Maven local repository",
                url: environment.directory(default: ".m2/repository"),
                category: .packageCache,
                risk: .medium
            ),
            CleanupTarget(
                id: "android-avd",
                name: "Android emulators",
                url: environment.directory("ANDROID_AVD_HOME", default: ".android/avd"),
                category: .userData,
                risk: .high
            ),
        ]
    }
}
