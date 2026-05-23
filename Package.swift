// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "hy-translator",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "HyTranslatorCore", targets: ["HyTranslatorCore"]),
        .executable(name: "hy-translator", targets: ["hy-translator"]),
        .executable(name: "HyTranslatorApp", targets: ["HyTranslatorApp"]),
        .executable(name: "hy-translator-tests", targets: ["hy-translator-tests"]),
    ],
    dependencies: [
        .package(path: "Vendor/mlx-swift-lm"),
        .package(url: "https://github.com/huggingface/swift-transformers", from: "1.3.0"),
    ],
    targets: [
        .target(
            name: "HyTranslatorCore"
        ),
        .target(
            name: "HyTranslatorMLX",
            dependencies: [
                "HyTranslatorCore",
                .product(name: "MLXLLM", package: "mlx-swift-lm"),
                .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
                .product(name: "MLXHuggingFace", package: "mlx-swift-lm"),
                .product(name: "Tokenizers", package: "swift-transformers"),
            ]
        ),
        .executableTarget(
            name: "hy-translator",
            dependencies: [
                "HyTranslatorCore",
                "HyTranslatorMLX",
            ]
        ),
        .executableTarget(
            name: "HyTranslatorApp",
            dependencies: [
                "HyTranslatorCore",
                "HyTranslatorMLX",
            ]
        ),
        .executableTarget(
            name: "hy-translator-tests",
            dependencies: ["HyTranslatorCore"]
        ),
    ]
)
