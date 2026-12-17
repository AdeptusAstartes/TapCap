// swift-tools-version: 6.2
//
//  Package.swift
//  Adept
//
//  Created on 12/15/26.
//

import PackageDescription

// Swift 6 with approachable concurrency (what Xcode's SWIFT_APPROACHABLE_CONCURRENCY turns on),
// and nonisolated by default, matching the app target.
let swiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances")
]

let package = Package(
    name: "Adept",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "AdeptCore", targets: ["AdeptCore"]),
        .executable(name: "adept", targets: ["adept"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
        .package(url: "https://github.com/tuist/XcodeProj", from: "9.17.0"),

        // XcodeProj's own path type, used to call it.
        .package(url: "https://github.com/kylef/PathKit", from: "1.0.1")
    ],
    targets: [
        .target(
            name: "AdeptCore",
            dependencies: [
                .product(name: "XcodeProj", package: "XcodeProj"),
                .product(name: "PathKit", package: "PathKit")
            ],

            // These explain the folders to people; they aren't part of the library.
            exclude: [
                "Android/README.md",
                "Devices/README.md",
                "Drawing/README.md",
                "Runners/README.md",
                "Takes/README.md",
                "Touches/README.md",
                "XcodeProjects/README.md"
            ],
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "adept",
            dependencies: [
                "AdeptCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "AdeptCoreTests",
            dependencies: ["AdeptCore"],
            resources: [
                .copy("Fixtures")
            ],
            swiftSettings: swiftSettings
        )
    ]
)
