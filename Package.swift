// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WindowInput",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "WindowInput"),
        .testTarget(name: "WindowInputTests", dependencies: ["WindowInput"]),
    ]
)
