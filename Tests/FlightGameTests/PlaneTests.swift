import XCTest
@testable import FlightGame
import FlightCore

final class PlaneTests: XCTestCase {
    func testNameIsCleanedUp() {
        XCTAssertEqual(Plane.cleanName("  Sky   Rocket \n"), "Sky Rocket")
        XCTAssertEqual(Plane.cleanName("   "), Plane.defaultName)
        XCTAssertEqual(Plane.cleanName("Supercalifragilistic").count, Plane.maxNameLength)
    }

    func testPlaneRoundTripsThroughJSON() throws {
        let plane = Plane(name: "Hawk", build: PlaneBuild(wing: .large, nose: .weight),
                          bodyPaint: .green, wingPaint: .white)
        let data = try JSONEncoder().encode(plane)
        XCTAssertEqual(try JSONDecoder().decode(Plane.self, from: data), plane)
    }

    func testNoRedPaint() {
        // Red is kept for stalls and the danger end of the ballast track.
        for paint in Plane.Paint.allCases {
            let c = paint.rgb
            XCTAssertFalse(c.red > 0.8 && c.green < 0.6 && c.blue < 0.4, "\(paint) reads as red or orange")
        }
    }

    func testStarsCountFlagsPassed() {
        XCTAssertEqual(StarFlags.stars(forDistance: 0), 0)
        XCTAssertEqual(StarFlags.stars(forDistance: Feet.toMetres(599)), 0)
        XCTAssertEqual(StarFlags.stars(forDistance: Feet.toMetres(600)), 1)
        XCTAssertEqual(StarFlags.stars(forDistance: Feet.toMetres(1200)), 2)
        XCTAssertEqual(StarFlags.stars(forDistance: Feet.toMetres(2000)), 3)
        XCTAssertEqual(StarFlags.nextFlag(after: Feet.toMetres(700))!, Feet.toMetres(1000), accuracy: 1e-9)
        XCTAssertNil(StarFlags.nextFlag(after: Feet.toMetres(1500)))
    }
}
