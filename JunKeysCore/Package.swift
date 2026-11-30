// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JunKeysCore",
    platforms: [.macOS(.v15)],
    products: [.library(name: "JunKeysCore", targets: ["JunKeysCore"])],
    targets: [
        .target(name: "JunKeysCore"),
        .testTarget(name: "JunKeysCoreTests", dependencies: ["JunKeysCore"]),
    ]
)
