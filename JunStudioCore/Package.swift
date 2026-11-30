// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "JunStudioCore",
    platforms: [.macOS(.v15)],
    products: [.library(name: "JunStudioCore", targets: ["JunStudioCore"])],
    targets: [
        .target(name: "JunStudioCore"),
        .testTarget(name: "JunStudioCoreTests", dependencies: ["JunStudioCore"]),
    ]
)
