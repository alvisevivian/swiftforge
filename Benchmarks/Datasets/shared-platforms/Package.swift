// swift-tools-version: 6.1
import PackageDescription
let package = Package(name: "SharedTheme", platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "SharedTheme", targets: ["SharedTheme"])], targets: [.target(name: "SharedTheme")])
