// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MergeOrbitCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "MergeOrbitCore", targets: ["MergeOrbitCore"]),
    ],
    targets: [
        .target(name: "MergeOrbitCore"),
        .testTarget(name: "MergeOrbitCoreTests", dependencies: ["MergeOrbitCore"]),
    ]
)
