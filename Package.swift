// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Squad",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "SquadCore",
            targets: ["SquadCore"]
        ),
        .executable(
            name: "Squad",
            targets: ["Squad"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", "1.2.2"..<"1.6.0")
    ],
    targets: [
        .target(
            name: "SquadCore",
            dependencies: [],
            path: "sources/squad_core",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "Squad",
            dependencies: [
                "SquadCore",
                .product(name: "SwiftTerm", package: "SwiftTerm")
            ],
            path: "sources/squad",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SquadTests",
            dependencies: ["SquadCore"],
            path: "tests/squad_tests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
