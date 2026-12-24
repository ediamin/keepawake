// swift-tools-version:5.9
import PackageDescription

// The app product is KeepAwakeApp because KeepAwake and keepawake collide on a case-insensitive disk.
let package = Package(
    name: "keep-awake",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "KeepAwakeCore"),
        .executableTarget(name: "KeepAwakeApp", dependencies: ["KeepAwakeCore"]),
        .executableTarget(name: "keepawake", dependencies: ["KeepAwakeCore"]),
        .testTarget(name: "KeepAwakeCoreTests", dependencies: ["KeepAwakeCore"]),
    ]
)
