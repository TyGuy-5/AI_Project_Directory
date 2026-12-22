// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScriptKit",
    platforms: [
        .iOS(.v18),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "ScriptKit",
            targets: ["ScriptKit"]
        )
    ],
    targets: [
        .target(
            name: "ScriptKit",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "ScriptKitTests",
            dependencies: ["ScriptKit"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
