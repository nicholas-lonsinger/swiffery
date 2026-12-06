// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "deadwood",
  platforms: [.macOS(.v14)],
  products: [
    .executable(name: "index-probe", targets: ["index-probe"])
  ],
  dependencies: [
    .package(
      url: "https://github.com/swiftlang/indexstore-db.git",
      revision: "4ac2d61669d869071ddb582a5821c345c32103cd"
    ),
    .package(url: "https://github.com/apple/swift-argument-parser.git", exact: "1.8.2"),
  ],
  targets: [
    .executableTarget(
      name: "index-probe",
      dependencies: [
        .product(name: "IndexStore", package: "indexstore-db"),
        .product(name: "ArgumentParser", package: "swift-argument-parser"),
      ],
      swiftSettings: [.swiftLanguageMode(.v6)]
    )
  ]
)
