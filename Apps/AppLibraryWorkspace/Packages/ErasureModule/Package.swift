// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ErasureModule",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(name: "ErasureModule", targets: ["ErasureModule"])
    ],
    targets: [
        .target(
            name: "ErasureModule"
        )
    ]
)
