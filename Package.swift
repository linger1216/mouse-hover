// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MouseHover",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "MouseHover", targets: ["MouseHover"])
    ],
    targets: [
        .executableTarget(
            name: "MouseHover",
            path: "MouseHover",
            exclude: ["Tests"],
            sources: ["App", "MenuBar", "Core", "Settings"]
        ),
        .testTarget(
            name: "MouseHoverTests",
            dependencies: ["MouseHover"],
            path: "MouseHover/Tests"
        )
    ]
)
