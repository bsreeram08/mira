// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Mira",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "LayoutCore"),
        .executableTarget(name: "Mira", dependencies: ["LayoutCore"]),
        .testTarget(name: "LayoutCoreTests", dependencies: ["LayoutCore"]),
    ]
)
