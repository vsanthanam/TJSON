// swift-tools-version: 6.4
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "TJSON",
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "TJSON",
            targets: ["TJSON"]
        ),
    ],
    traits: [
        .trait(
            name: "DifferentialTesting",
            description: "Exposes internal entry points to the differential tests in the Benchmarks package."
        ),
    ],
    targets: [
        // Targets are the basic building blocks of a package, defining a module or a test suite.
        // Targets can depend on other targets in this package and products from dependencies.
        .target(
            name: "TJSON",
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
        .testTarget(
            name: "TJSONTests",
            dependencies: ["TJSON"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
    ]
)
