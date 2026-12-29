// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FileConverter",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "ConverterCore"),
        .executableTarget(name: "FileConverter", dependencies: ["ConverterCore"]),
        .testTarget(name: "ConverterCoreTests", dependencies: ["ConverterCore"]),
    ]
)
