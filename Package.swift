// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AGPotion",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "AGPotion", targets: ["AGPotion"])
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "AGPotion",
            dependencies: [],
            path: "Sources/AGPotion"
        )
    ]
)
