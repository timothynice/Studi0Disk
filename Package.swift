// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "Studi0Disk", platforms: [.macOS(.v14)], products: [
    .library(name: "Studi0DiskCore", targets: ["Studi0DiskCore"]),
    .executable(name: "Studi0Disk", targets: ["Studi0Disk"]),
    .executable(name: "diskctl", targets: ["DiskCLI"])
], targets: [
    .target(name: "Studi0DiskCore"),
    .executableTarget(name: "Studi0Disk", dependencies: ["Studi0DiskCore"]),
    .executableTarget(name: "DiskCLI", dependencies: ["Studi0DiskCore"]),
    .testTarget(name: "Studi0DiskCoreTests", dependencies: ["Studi0DiskCore"])
], swiftLanguageModes: [.v5])
