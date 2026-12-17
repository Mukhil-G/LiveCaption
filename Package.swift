// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Typewake",
  platforms: [.macOS(.v15)],
  targets: [
    .target(name: "AudioRing"),
    .target(name: "CaptionCore", dependencies: ["AudioRing"]),
    .executableTarget(name: "Typewake", dependencies: ["CaptionCore"]),
    .testTarget(name: "CaptionCoreTests", dependencies: ["CaptionCore", "AudioRing"]),
  ]
)
