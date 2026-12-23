// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LyricVdoKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "LyricCore", targets: ["LyricCore"]),
        .library(name: "LyricRender", targets: ["LyricRender"]),
        .library(name: "LyricMedia", targets: ["LyricMedia"]),
        .library(name: "LyricEditor", targets: ["LyricEditor"]),
    ],
    targets: [
        .target(name: "LyricCore"),
        .target(name: "LyricRender", dependencies: ["LyricCore"], resources: [.copy("Resources/Fonts")]),
        .target(name: "LyricMedia", dependencies: ["LyricCore", "LyricRender"]),
        .target(name: "LyricEditor", dependencies: ["LyricCore", "LyricRender", "LyricMedia"]),
        .testTarget(name: "LyricEditorTests", dependencies: ["LyricEditor"]),
        .testTarget(name: "LyricCoreTests", dependencies: ["LyricCore"]),
        .testTarget(name: "LyricRenderTests", dependencies: ["LyricRender"]),
        .testTarget(name: "LyricMediaTests", dependencies: ["LyricMedia"], resources: [.copy("Resources")]),
    ]
)
