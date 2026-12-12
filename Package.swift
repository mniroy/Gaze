// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "MenuBarScrcpy",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .target(
            name: "MenuBarScrcpyCore"
        ),
        .executableTarget(
            name: "MenuBarScrcpy",
            dependencies: ["MenuBarScrcpyCore"]
        ),
        .testTarget(
            name: "MenuBarScrcpyTests",
            dependencies: ["MenuBarScrcpyCore"]
        ),
    ]
)
