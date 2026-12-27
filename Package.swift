// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tamarind",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TamarindCore", targets: ["TamarindCore"]),
        .library(name: "TamarindSystem", targets: ["TamarindSystem"]),
    ],
    targets: [
        .target(name: "TamarindCore"),
        .target(name: "TamarindSystem", dependencies: ["TamarindCore"]),
    ]
)
