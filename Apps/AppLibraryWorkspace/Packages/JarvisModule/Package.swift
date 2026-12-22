// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "JarvisModule",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(name: "JarvisModule", targets: ["JarvisModule"])
    ],
    dependencies: [
        // Optional: LocalLLMService.swift wraps MLXLLM/MLXLMCommon in #if canImport(...).
        // Add mlx-swift-lm here if you want on-device MLX LLM inference enabled:
        // .package(url: "https://github.com/ml-explore/mlx-swift-lm", exact: "2.31.3")
    ],
    targets: [
        .target(
            name: "JarvisModule",
            dependencies: [
                // .product(name: "MLXLLM", package: "mlx-swift-lm"),
                // .product(name: "MLXLMCommon", package: "mlx-swift-lm")
            ],
            exclude: [
                "App/JARVISApp.swift",
                "Resources/Info.plist"
            ],
            resources: [
                .process("Resources/Assets.xcassets"),
                .process("Resources/context.md")
            ]
        )
    ]
)
