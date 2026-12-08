// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScrollableEmbed",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "scrollable-embed", targets: ["ScrollableEmbed"])],
    dependencies: [
        .package(
            url: "https://github.com/maralski/gemma-embed-swift.git",
            revision: "5d10200c6a6dfd4cece6b34e3707f3972c153ef1"
        )
    ],
    targets: [
        .executableTarget(
            name: "ScrollableEmbed",
            dependencies: [.product(name: "GemmaEmbed", package: "gemma-embed-swift")]
        )
    ]
)
