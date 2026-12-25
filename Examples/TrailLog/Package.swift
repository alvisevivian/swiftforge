// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "TrailLog",
    platforms: [.iOS(.v16), .macOS(.v13), .watchOS(.v9), .visionOS(.v1)],
    products: [.library(name: "TrailLog", targets: ["TrailLog"])],
    targets: [.target(name: "TrailLog")]
)
