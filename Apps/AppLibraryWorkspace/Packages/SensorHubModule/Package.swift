// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SensorHubModule",
    platforms: [
        .iOS(.v18)
    ],
    products: [
        .library(name: "SensorHubModule", targets: ["SensorHubModule"])
    ],
    dependencies: [
        .package(path: "../ScriptKit")
    ],
    targets: [
        .target(
            name: "SensorHubModule",
            dependencies: [
                .product(name: "ScriptKit", package: "ScriptKit")
            ],
            exclude: [
                "App/SensorHubApp.swift",
                "SensorHubCore.swift",
                "SensorHubUI.swift",
                "Info.plist",
                "Resources/Info.plist",
                "Resources/iPhoneSensorHubApp.entitlements"
            ],
            resources: [
                .process("Assets.xcassets"),
                .process("Resources/instrument_design_guide.json"),
                .process("Resources/sensor_theory_reference.json"),
                .process("Resources/star_catalog.json")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .defaultIsolation(MainActor.self),
                // Uncomment capabilities supported by your Apple Developer signing profile:
                // .define("NFC_ENABLED"),
                // .define("HEALTHKIT_ENABLED"),
                // .define("SHAZAMKIT_ENABLED")
            ]
        )
    ]
)
