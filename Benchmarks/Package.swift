// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "TJSONBenchmarks",
    platforms: [
        .macOS(.v13)
    ],
    dependencies: [
        .package(name: "TJSON", path: "..", traits: ["DifferentialTesting"])
    ],
    targets: [
        .target(
            name: "CYYJSON",
            cSettings: [
                .unsafeFlags(["-O3"])
            ]
        ),
        .target(
            name: "CYYJSONControl",
            cSettings: [
                .headerSearchPath("../CYYJSON/include"),
                .unsafeFlags(["-O3"])
            ]
        ),
        .executableTarget(
            name: "tjson-diff",
            dependencies: [
                "CYYJSON",
                .product(name: "TJSON", package: "TJSON")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "tjson-bench",
            dependencies: [
                "CYYJSON",
                "CYYJSONControl",
                .product(name: "TJSON", package: "TJSON")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
