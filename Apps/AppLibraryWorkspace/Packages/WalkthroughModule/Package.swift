// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WalkthroughModule",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(name: "WalkthroughModule", targets: ["WalkthroughModule"])
    ],
    targets: [
        .target(
            name: "WalkthroughModule"
        )
    ]
)
