// swift-tools-version: 5.10
//
// Trimmed local copy of the upstream Argmax package
// (https://github.com/argmaxinc/argmax-oss-swift, MIT license).
//
// Only ArgmaxCore + WhisperKit are kept: the CLI, TTSKit and SpeakerKit
// targets are not used by the teleprompter, and dropping them removes the
// swift-argument-parser dependency. The upstream sources vendor
// swift-transformers inside ArgmaxCore/External, so this package has no
// external dependencies at all and can be built fully offline.
import PackageDescription

let settings: [SwiftSetting] = [
    .enableExperimentalFeature("StrictConcurrency")
]

let package = Package(
    name: "argmax-oss-swift",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(name: "WhisperKit", targets: ["WhisperKit"])
    ],
    targets: [
        .target(
            name: "ArgmaxCore",
            swiftSettings: settings
        ),
        .target(
            name: "WhisperKit",
            dependencies: ["ArgmaxCore"],
            swiftSettings: settings
        )
    ],
    swiftLanguageVersions: [.v5]
)
