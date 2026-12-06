// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "swiffery",
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", from: "604.0.0")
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
    ]
)
