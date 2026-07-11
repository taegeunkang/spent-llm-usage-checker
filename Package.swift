// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Spent",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Spent", targets: ["Spent"]),
        .executable(name: "SpentRelay", targets: ["SpentRelay"])
    ],
    targets: [
        .target(name: "SpentCore"),
        .executableTarget(
            name: "Spent",
            dependencies: ["SpentCore"],
            resources: [.process("Resources")]
        ),
        .executableTarget(name: "SpentRelay", dependencies: ["SpentCore"]),
        .testTarget(name: "SpentCoreTests", dependencies: ["SpentCore"]),
        .testTarget(name: "SpentTests", dependencies: ["Spent", "SpentCore"])
    ]
)
