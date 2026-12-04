// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "MetaSelfCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "MetaSelfCore", targets: ["MetaSelfCore"])],
    targets: [
        .target(name: "MetaSelfCore", resources: [.process("Resources")]),
        .executableTarget(name: "MetaSelfAPIChecks", dependencies: ["MetaSelfCore"], path: "Checks")
    ]
)
