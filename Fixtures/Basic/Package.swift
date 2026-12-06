// swift-tools-version: 6.0

import PackageDescription

let package = Package(
  name: "Basic",
  targets: [
    .target(name: "Shapes"),
    .executableTarget(name: "shapes-tool", dependencies: ["Shapes"]),
    .testTarget(name: "ShapesTests", dependencies: ["Shapes"]),
  ]
)
