// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PlumCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "PlumCore",
            targets: ["PlumCore"]
        )
    ],
    targets: [
        .target(
            name: "PlumCore",
            path: "Sources/PlumCore"
        ),
        .testTarget(
            name: "PlumCoreTests",
            dependencies: ["PlumCore"],
            path: "Tests/PlumCoreTests"
        )
    ]
)
