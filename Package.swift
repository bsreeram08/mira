// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "display-layouts",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "LayoutCore"),
        .executableTarget(name: "display-layouts", dependencies: ["LayoutCore"]),
        .executableTarget(name: "WindowMover", dependencies: ["LayoutCore"]),
        .testTarget(name: "LayoutCoreTests", dependencies: ["LayoutCore"]),
    ]
)
