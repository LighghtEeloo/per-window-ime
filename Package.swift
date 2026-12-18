// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PerWindowIME",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "PerWindowIME"),
        .testTarget(name: "PerWindowIMETests", dependencies: ["PerWindowIME"]),
    ]
)
