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
        .systemLibrary(
            name: "CSQLite",
            path: "Sources/CSQLite"
        ),
        .target(
            name: "AyuGramCore",
            dependencies: ["CSQLite"],
            path: "Sources/AyuGramCore"
        ),
        .testTarget(
            name: "AyuGramCoreTests",
            dependencies: ["AyuGramCore"],
            path: "Tests/AyuGramCoreTests"
        )
    ]
)
