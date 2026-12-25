// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EdgeAISubHUD",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "EdgeHUDCore",
            targets: ["EdgeHUDCore"]
        ),
        .executable(
            name: "EdgeAISubHUD",
            targets: ["EdgeAISubHUD"]
        )
    ],
    targets: [
        .target(
            name: "EdgeHUDCore",
            path: "Sources/EdgeHUDCore"
        ),
        .executableTarget(
            name: "EdgeAISubHUD",
            dependencies: ["EdgeHUDCore"],
            path: "Sources/EdgeAISubHUD",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "EdgeHUDCoreTests",
            dependencies: ["EdgeHUDCore"],
            path: "Tests/EdgeHUDCoreTests"
        )
    ]
)
