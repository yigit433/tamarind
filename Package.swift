// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tamarind",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TamarindCore", targets: ["TamarindCore"]),
        .library(name: "TamarindSystem", targets: ["TamarindSystem"]),
        .library(name: "TamarindCleaners", targets: ["TamarindCleaners"]),
    ],
    targets: [
        .target(name: "TamarindCore"),
        .target(name: "TamarindSystem", dependencies: ["TamarindCore"]),
        .target(name: "TamarindCleaners", dependencies: ["TamarindCore"]),
    ]
)
