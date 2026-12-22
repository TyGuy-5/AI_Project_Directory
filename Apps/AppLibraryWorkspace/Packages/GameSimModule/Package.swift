// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "GameSimModule",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(name: "GameSimModule", targets: ["GameSimModule"])
    ],
    targets: [
        .target(
            name: "GameSimModule",
            exclude: [
                "GameSimApp.swift"
            ],
            resources: [
                .process("Assets.xcassets")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .defaultIsolation(MainActor.self)
            ]
        )
    ]
)
