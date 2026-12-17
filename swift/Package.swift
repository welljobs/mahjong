// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MahjongGuizhou",
    platforms: [.macOS(.v12), .iOS(.v15)],
    products: [
        .library(name: "BjMJCore", targets: ["BjMJCore"]),
        .library(name: "BjMJGame", targets: ["BjMJGame"]),
        .executable(name: "BjMJApp", targets: ["BjMJApp"]),
    ],
    targets: [
        .target(
            name: "BjMJCore",
            resources: [.copy("Resources/tbl")]
        ),
        .target(
            name: "BjMJGame",
            dependencies: ["BjMJCore"]
        ),
        .executableTarget(
            name: "BjMJApp",
            dependencies: ["BjMJCore", "BjMJGame"],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "BjMJCoreTests",
            dependencies: ["BjMJCore", "BjMJGame", "BjMJApp"]
        ),
    ]
)
