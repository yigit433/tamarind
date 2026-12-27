// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tamarind",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TamarindCore", targets: ["TamarindCore"]),
        .library(name: "TamarindSystem", targets: ["TamarindSystem"]),
        .library(name: "TamarindCleaners", targets: ["TamarindCleaners"]),
        .library(name: "TamarindApp", targets: ["TamarindApp"]),
        .executable(name: "tamarind-scan", targets: ["tamarind-scan"]),
    ],
    targets: [
        .target(name: "TamarindCore"),
        .target(name: "TamarindSystem", dependencies: ["TamarindCore"]),
        .target(name: "TamarindCleaners", dependencies: ["TamarindCore"]),
        .target(name: "TamarindApp", dependencies: ["TamarindCore", "TamarindSystem", "TamarindCleaners"]),
        .executableTarget(
            name: "tamarind-scan",
            dependencies: ["TamarindApp", "TamarindCleaners", "TamarindCore"]
        ),
        .testTarget(
            name: "TamarindTests",
            dependencies: ["TamarindApp", "TamarindCore", "TamarindSystem", "TamarindCleaners"]
        ),
    ]
)
