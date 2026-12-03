// swift-tools-version: 5.9
import PackageDescription

let package = Package(name: "AutoCorrectMac", platforms: [.macOS(.v14)], targets: [
    .target(name: "CorrectionCore"),
    .executableTarget(name: "AutoCorrectMac", dependencies: ["CorrectionCore"]),
    .testTarget(name: "CorrectionCoreTests", dependencies: ["CorrectionCore"])
])
