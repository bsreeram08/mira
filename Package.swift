// swift-tools-version:5.9
import PackageDescription

// tools/tinyasr.sh builds this library and install.sh passes it on. Without it, Mira only has Apple's speech model.
let tinyASR = Context.environment["TINYASR_LIB"]

let package = Package(
    name: "Mira",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "LayoutCore"),
        .target(name: "TinyASR", exclude: ["LICENSE"]),
        .executableTarget(name: "Mira", dependencies: ["LayoutCore"] + (tinyASR == nil ? [] : ["TinyASR"]),
                          swiftSettings: tinyASR == nil ? [] : [.define("TINYASR")],
                          linkerSettings: tinyASR.map { [.unsafeFlags([$0])] } ?? []),
        .testTarget(name: "LayoutCoreTests", dependencies: ["LayoutCore"]),
    ]
)
