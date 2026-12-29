// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PostureGuard",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "PostureCore", targets: ["PostureCore"]),
        .executable(name: "PostureGuard", targets: ["PostureGuard"])
    ],
    targets: [
        .target(
            name: "PostureCore",
            dependencies: []
        ),
        .executableTarget(
            name: "PostureGuard",
            dependencies: ["PostureCore"]
        ),
        .testTarget(
            name: "PostureCoreTests",
            dependencies: ["PostureCore"]
        )
    ]
)
