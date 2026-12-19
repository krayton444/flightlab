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
        // Game rules (stars, players, the hangar's checks), on top of the
        // flight model.
        .target(name: "FlightGame", dependencies: ["FlightCore"]),
        .testTarget(name: "FlightGameTests", dependencies: ["FlightGame"])
    ]
)
