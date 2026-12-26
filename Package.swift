// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MMonitor",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "MMonitor",
            path: "Sources/MMonitor",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
