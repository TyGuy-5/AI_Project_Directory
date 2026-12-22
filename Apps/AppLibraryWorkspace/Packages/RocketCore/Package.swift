// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "RocketCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "RocketCore", targets: ["RocketCore"])
    ],
    targets: [
        .target(name: "RocketCore"),
        .testTarget(name: "RocketCoreTests", dependencies: ["RocketCore"])
    ]
)