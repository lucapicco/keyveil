// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Keyveil",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Keyveil",
            path: "Sources/Keyveil"
        )
    ],
    swiftLanguageVersions: [.v5]
)
