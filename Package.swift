// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Teleprompter",
    defaultLocalization: "fa",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "TeleprompterApp", targets: ["TeleprompterApp"]),
        .library(name: "TeleprompterCore", targets: ["TeleprompterCore"])
    ],
    dependencies: [
        .package(path: "Vendor/argmax-oss-swift")
    ],
    targets: [
        .target(
            name: "TeleprompterCore"
        ),
        .executableTarget(
            name: "TeleprompterApp",
            dependencies: [
                "TeleprompterCore",
                .product(name: "WhisperKit", package: "argmax-oss-swift")
            ]
        ),
        .testTarget(
            name: "TeleprompterCoreTests",
            dependencies: ["TeleprompterCore"]
        )
    ]
)
