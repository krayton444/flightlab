// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FlightCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "FlightCore", targets: ["FlightCore"])
    ],
    targets: [
        .target(name: "FlightCore"),
        .testTarget(name: "FlightCoreTests", dependencies: ["FlightCore"])
    ]
)
