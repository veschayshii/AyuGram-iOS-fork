// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AyuGramCore",
    platforms: [
        .iOS(.v15),
        .macOS(.v12)
    ],
    products: [
        .library(name: "AyuGramCore", targets: ["AyuGramCore"])
    ],
    targets: [
        .target(
            name: "AyuGramCore",
            path: "Sources/AyuGramCore",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        .testTarget(
            name: "AyuGramCoreTests",
            dependencies: ["AyuGramCore"],
            path: "Tests/AyuGramCoreTests"
        )
    ]
)
