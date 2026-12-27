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
    ],
    targets: [
        .target(name: "TamarindCore"),
        .target(name: "TamarindSystem", dependencies: ["TamarindCore"]),
        .target(name: "TamarindCleaners", dependencies: ["TamarindCore"]),
        .target(name: "TamarindApp", dependencies: ["TamarindCore", "TamarindSystem", "TamarindCleaners"]),
    ]
)
