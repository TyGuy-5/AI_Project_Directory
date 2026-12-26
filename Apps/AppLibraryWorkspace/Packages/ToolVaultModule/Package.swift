// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ToolVaultModule",
    platforms: [
        .iOS(.v18)
    ],
    products: [
        .library(name: "ToolVaultModule", targets: ["ToolVaultModule"])
    ],
    targets: [
        .target(
            name: "ToolVaultModule",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
