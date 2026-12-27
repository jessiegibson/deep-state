// swift-tools-version: 5.10
// Measurement spike for REGRESSION_REGISTER.md Part 4: does SpeakerKit label real
// meetings well enough to ship? Same package and version the app pins.
import PackageDescription

let package = Package(
    name: "speakerkit-spike",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/argmaxinc/argmax-oss-swift.git", exact: "1.0.0"),
    ],
    targets: [
        .executableTarget(
            name: "spike",
            dependencies: [
                .product(name: "WhisperKit", package: "argmax-oss-swift"),
                .product(name: "SpeakerKit", package: "argmax-oss-swift"),
            ]
        ),
    ]
)
