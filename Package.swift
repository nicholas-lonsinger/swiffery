// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "swiffery",
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "604.0.0"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.8.2"),
    ],
    targets: [
        .systemLibrary(name: "CIndexStore"),
        .target(
            name: "IndexStoreReader",
            dependencies: ["CIndexStore"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "SourceFacts",
            dependencies: [
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "ResourceReferences",
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "Reachability",
            dependencies: ["IndexStoreReader", "ResourceReferences", "SourceFacts"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .executableTarget(
            name: "swiffery",
            dependencies: [
                "IndexStoreReader",
                "Reachability",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "IndexStoreReaderTests",
            dependencies: ["IndexStoreReader"],
            exclude: ["Fixtures"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "SourceFactsTests",
            dependencies: ["SourceFacts", "IndexStoreReader"],
            exclude: ["Fixtures"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "ResourceReferencesTests",
            dependencies: ["ResourceReferences"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "SwifferyTests",
            dependencies: ["IndexStoreReader"],
            exclude: ["Fixtures"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "ReachabilityTests",
            dependencies: ["IndexStoreReader", "Reachability", "ResourceReferences", "SourceFacts"],
            exclude: ["Fixtures"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
    ]
)
