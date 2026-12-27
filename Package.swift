// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ChipTail",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "ChipTail",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "ChipTailTests", dependencies: ["ChipTail"])
    ]
)
