// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PipCore",
    platforms: [
        .macOS(.v14),
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "PipCore",
            targets: ["PipCore"]
        )
    ],
    targets: [
        .target(
            name: "PipCore",
            path: "Sources/PipCore"
        ),
        .testTarget(
            name: "PipCoreTests",
            dependencies: ["PipCore"],
            path: "Tests/PipCoreTests"
        )
    ]
)
