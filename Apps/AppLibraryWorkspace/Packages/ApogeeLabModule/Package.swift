// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ApogeeLabModule",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(name: "ApogeeLabModule", targets: ["ApogeeLabModule"])
    ],
    dependencies: [
        .package(path: "../RocketCore")
    ],
    targets: [
        .target(
            name: "ApogeeLabModule",
            dependencies: [
                .product(name: "RocketCore", package: "RocketCore")
            ],
            exclude: [
                "App/ApogeeLabApp.swift",
                "Resources/AppIconGenerator.swift"
            ],
            resources: [
                .process("Resources/Assets.xcassets"),
                .process("Resources/missions.json"),
                .process("Resources/parts.json"),
                .copy("Resources/PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
