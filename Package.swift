// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FlightCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "FlightCore", targets: ["FlightCore"]),
        .library(name: "FlightGame", targets: ["FlightGame"])
    ],
    targets: [
        .target(name: "FlightCore"),
        .testTarget(name: "FlightCoreTests", dependencies: ["FlightCore"]),
        // Game rules (prediction scoring), separate from the flight model.
        .target(name: "FlightGame"),
        .testTarget(name: "FlightGameTests", dependencies: ["FlightGame"])
    ]
)
