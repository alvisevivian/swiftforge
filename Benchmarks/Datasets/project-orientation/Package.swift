// swift-tools-version: 6.1
import PackageDescription
let package = Package(name: "Journal", platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "Journal", targets: ["Journal"])], targets: [.target(name: "Journal")])
