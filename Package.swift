// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Inkcrate",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Inkcrate", targets: ["InkcrateApp"]),
        .library(name: "InkcrateCore", targets: ["InkcrateCore"]),
        .library(name: "InkcrateLibrary", targets: ["InkcrateLibrary"]),
        .library(name: "InkcratePlayback", targets: ["InkcratePlayback"]),
        .library(name: "InkcrateUI", targets: ["InkcrateUI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.12.1"),
        .package(url: "https://github.com/sbooth/SFBAudioEngine.git", from: "0.15.0"),
    ],
    targets: [
        .target(
            name: "InkcrateCore",
            swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
        ),
        .target(
            name: "InkcrateLibrary",
            dependencies: [
                "InkcrateCore",
                .product(name: "GRDB", package: "GRDB.swift"),
            ],
            swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
        ),
        .target(
            name: "InkcratePlayback",
            dependencies: [
                "InkcrateCore",
                .product(name: "SFBAudioEngine", package: "SFBAudioEngine"),
            ],
            swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
        ),
        .target(
            name: "InkcrateUI",
            dependencies: ["InkcrateCore", "InkcrateLibrary", "InkcratePlayback"],
            swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
        ),
        .executableTarget(
            name: "InkcrateApp",
            dependencies: [
                "InkcrateCore",
                "InkcrateLibrary",
                "InkcratePlayback",
                "InkcrateUI",
            ],
            swiftSettings: [.enableUpcomingFeature("ExistentialAny")]
        ),
        .testTarget(name: "InkcrateCoreTests", dependencies: ["InkcrateCore"]),
        .testTarget(
            name: "InkcrateLibraryTests",
            dependencies: ["InkcrateLibrary"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "InkcratePlaybackTests",
            dependencies: ["InkcratePlayback"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
