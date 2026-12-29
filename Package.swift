// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacSleep",
    defaultLocalization: "zh-Hans",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MacSleep", targets: ["MacSleep"])
    ],
    targets: [
        .target(name: "SleepCore"),
        .executableTarget(name: "MacSleep", dependencies: ["SleepCore"]),
        .testTarget(name: "SleepCoreTests", dependencies: ["SleepCore"]),
        .testTarget(name: "MacSleepTests", dependencies: ["MacSleep"]),
    ]
)
