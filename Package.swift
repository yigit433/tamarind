// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tamarind",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TamarindCore", targets: ["TamarindCore"]),
    ],
    targets: [
        .target(name: "TamarindCore"),
    ]
)
