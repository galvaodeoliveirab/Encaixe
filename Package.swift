// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Encaixe",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "EncaixeCore"),
        .executableTarget(name: "Encaixe", dependencies: ["EncaixeCore"]),
        .testTarget(name: "EncaixeCoreTests", dependencies: ["EncaixeCore"]),
    ]
)
