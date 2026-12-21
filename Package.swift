// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KubeKiddy",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "KubeKiddy"),
        .testTarget(name: "KubeKiddyTests", dependencies: ["KubeKiddy"]),
    ]
)
