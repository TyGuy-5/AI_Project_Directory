// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AtelierModule",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(name: "AtelierModule", targets: ["AtelierModule"])
    ],
    targets: [
        .target(
            name: "AtelierModule"
        )
    ]
)
