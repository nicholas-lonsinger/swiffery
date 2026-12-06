// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "swiffery",
    targets: [
        .systemLibrary(name: "CIndexStore"),
        .target(
            name: "IndexStoreReader",
            dependencies: ["CIndexStore"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "IndexStoreReaderTests",
            dependencies: ["IndexStoreReader"],
            exclude: ["Fixtures"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
    ]
)
