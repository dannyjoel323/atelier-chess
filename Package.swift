// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AtelierChess",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "AtelierChess", targets: ["AtelierChess"])
    ],
    targets: [
        .executableTarget(
            name: "AtelierChess",
            path: "Sources/AtelierChess",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
