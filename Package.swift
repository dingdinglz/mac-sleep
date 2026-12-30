// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacSleep",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MacSleep", targets: ["MacSleep"])
    ],
    targets: [
        .target(name: "SleepCore", resources: [.process("Resources")]),
        .executableTarget(name: "MacSleep", dependencies: ["SleepCore"]),
        .testTarget(name: "SleepCoreTests", dependencies: ["SleepCore"]),
        .testTarget(name: "MacSleepTests", dependencies: ["MacSleep", "SleepCore"]),
    ]
)
