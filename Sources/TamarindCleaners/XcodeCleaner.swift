import Foundation
import TamarindCore

/// Xcode, simulators, SwiftPM and CocoaPods.
public final class XcodeCleaner: CleanupProvider {
    public let id = "xcode"
    private let environment: ToolEnvironment

    public init(environment: ToolEnvironment) {
        self.environment = environment
    }

    public func targets() -> [CleanupTarget] {
        [
            CleanupTarget(
                id: "xcode-derived-data",
                name: "Xcode DerivedData",
                url: environment.directory(default: "Library/Developer/Xcode/DerivedData"),
                category: .buildCache,
                risk: .low,
                processNames: ["Xcode", "xcodebuild"]
            ),
            CleanupTarget(
                id: "simulator-caches",
                name: "Simulator caches",
                url: environment.directory(default: "Library/Developer/CoreSimulator/Caches"),
                category: .buildCache,
                risk: .low,
                processNames: ["Simulator"]
            ),
            CleanupTarget(
                id: "swiftpm",
                name: "SwiftPM cache",
                url: environment.directory(default: "Library/Caches/org.swift.swiftpm"),
                category: .packageCache,
                risk: .low,
                processNames: ["Xcode", "xcodebuild", "swift-build", "swift-package"]
            ),
            CleanupTarget(
                id: "cocoapods",
                name: "CocoaPods cache",
                url: environment.directory(default: "Library/Caches/CocoaPods"),
                category: .packageCache,
                risk: .low,
                processNames: ["pod", "ruby"]
            ),
            CleanupTarget(
                id: "ios-device-support",
                name: "iOS device support",
                url: environment.directory(default: "Library/Developer/Xcode/iOS DeviceSupport"),
                category: .developerTool,
                risk: .medium
            ),
            CleanupTarget(
                id: "simulator-devices",
                name: "Simulator devices",
                url: environment.directory(default: "Library/Developer/CoreSimulator/Devices"),
                category: .developerTool,
                risk: .medium
            ),
            CleanupTarget(
                id: "xcode-archives",
                name: "Xcode archives",
                url: environment.directory(default: "Library/Developer/Xcode/Archives"),
                category: .userData,
                risk: .high
            ),
        ]
    }
}
