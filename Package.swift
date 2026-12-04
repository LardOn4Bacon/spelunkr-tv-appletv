// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SpelunkrCore",
    platforms: [
        .macOS(.v14),
        .tvOS(.v17),
    ],
    products: [
        .library(name: "SpelunkrCore", targets: ["SpelunkrCore"]),
    ],
    targets: [
        .target(
            name: "SpelunkrCore",
            resources: [
                .copy("Resources/lineup.json"),
            ]
        ),
        .testTarget(
            name: "SpelunkrCoreTests",
            dependencies: ["SpelunkrCore"]
        ),
    ]
)
