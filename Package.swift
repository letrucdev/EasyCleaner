// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "EasyCleaner",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "EasyCleaner", path: "Sources/EasyCleaner")
    ]
)
