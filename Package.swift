// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "SwiftForge",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "ForgeCore", targets: ["ForgeCore"]),
        .executable(name: "swiftforge", targets: ["ForgeCLI"])
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "601.0.1"),
        .package(url: "https://github.com/apple/swift-argument-parser.git", exact: "1.6.1")
    ],
    targets: [
        .target(name: "ForgeCore", dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax"),
            .product(name: "SwiftParser", package: "swift-syntax")
        ]),
        .target(name: "ForgeMCP", dependencies: ["ForgeCore"]),
        .executableTarget(name: "ForgeCLI", dependencies: [
            "ForgeCore", "ForgeMCP", .product(name: "ArgumentParser", package: "swift-argument-parser")
        ]),
        .testTarget(name: "ForgeCoreTests", dependencies: ["ForgeCore", "ForgeMCP"])
    ]
)
