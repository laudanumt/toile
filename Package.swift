// swift-tools-version: 6.2
import PackageDescription

// Tools 6.2 is needed for the macOS 26 platform value, which the rich text editor
// requires. The language mode is pinned to 5 on purpose: moving to Swift 6's strict
// concurrency is a separate job, and bundling it with a text-formatting change would
// make both harder to reason about.
let package = Package(
    name: "ToileCore",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "ToileCore", targets: ["ToileCore"])
    ],
    targets: [
        .target(name: "ToileCore",
                resources: [.process("Fonts")],
                swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(name: "ToileCoreTests", dependencies: ["ToileCore"],
                    swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
