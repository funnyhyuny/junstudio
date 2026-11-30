// swift-tools-version:6.0
// Renders the drone loops from the built-in synth. See Sources/RenderDrones/main.swift.
import PackageDescription
let package = Package(name: "RenderDrones", platforms: [.macOS(.v15)],
  dependencies: [.package(path: "../../JunStudioCore")],
  targets: [.executableTarget(name: "RenderDrones", dependencies: [.product(name: "JunStudioCore", package: "JunStudioCore")])])
