// swift-tools-version: 6.2
//
//  Package.swift
//  TapCap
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
    name: "TapCap",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .library(name: "TapCapCore", targets: ["TapCapCore"]),
        .executable(name: "tapcap", targets: ["tapcap"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
        .package(url: "https://github.com/tuist/XcodeProj", from: "9.17.0"),

        // XcodeProj's own path type, used to call it.
        .package(url: "https://github.com/kylef/PathKit", from: "1.0.1"),

        // Reads Kotlin and Java code, to find Android tests. Kotlin is pinned to a commit because its last
        // release (0.3.8) loses track of some tests' classes; use a release once there's a newer one.
        .package(url: "https://github.com/tree-sitter/swift-tree-sitter", from: "0.10.0"),
        .package(url: "https://github.com/fwcd/tree-sitter-kotlin", revision: "d6af96d2e23ef0a8ff5ab512864378cf08fba311"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-java", from: "0.23.5"),

        // The Model Context Protocol, for `tapcap mcp`. Only the CLI uses it.
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk", from: "1.0.0")
    ],
    targets: [
        .target(
            name: "TapCapCore",
            dependencies: [
                .product(name: "XcodeProj", package: "XcodeProj"),
                .product(name: "PathKit", package: "PathKit"),
                .product(name: "SwiftTreeSitter", package: "swift-tree-sitter"),
                .product(name: "TreeSitterKotlin", package: "tree-sitter-kotlin"),
                .product(name: "TreeSitterJava", package: "tree-sitter-java")
            ],

            // These explain the folders to people; they aren't part of the library.
            exclude: [
                "Android/README.md",
                "Devices/README.md",
                "Drawing/README.md",
                "Runners/README.md",
                "Styles/README.md",
                "Takes/README.md",
                "Touches/README.md",
                "XcodeProjects/README.md"
            ],
            swiftSettings: swiftSettings
        ),
        .executableTarget(
            name: "tapcap",
            dependencies: [
                "TapCapCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "MCP", package: "swift-sdk")
            ],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "TapCapCoreTests",
            dependencies: ["TapCapCore"],
            resources: [
                .copy("Fixtures")
            ],
            swiftSettings: swiftSettings
        ),

        // The TapCap CLI itself, run as a person runs it, on a home folder of its own.
        .testTarget(
            name: "CLITests",
            dependencies: ["TapCapCore", "tapcap"],
            swiftSettings: swiftSettings
        ),

        // Real takes on a simulator and an emulator. Skipped unless Scripts/test-takes.sh runs them.
        .testTarget(
            name: "DeviceTests",
            dependencies: ["TapCapCore"],
            swiftSettings: swiftSettings
        )
    ]
)
