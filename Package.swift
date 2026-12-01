// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "WhyApp",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(
            name: "WhyApp",
            path: "Sources/WhyApp",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
