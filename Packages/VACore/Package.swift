// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VACore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "VACore", targets: ["VACore"])],
    targets: [
        .target(name: "VACore"),
        .testTarget(name: "VACoreTests", dependencies: ["VACore"]),
    ]
)
