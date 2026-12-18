import XCTest
@testable import FlightGame

final class BallastTests: XCTestCase {
    func testWeightPutsTheCentreOfGravityWhereTheSliderSays() {
        for cg in stride(from: -0.075, through: -0.015, by: 0.01) {
            let xb = Ballast.weightX(forCentreOfGravity: cg)
            let combined = ((Ballast.totalMass - Ballast.weightMass) * Ballast.emptyCentreOfGravityX
                            + Ballast.weightMass * xb) / Ballast.totalMass
            XCTAssertEqual(combined, cg, accuracy: 1e-12)
        }
    }

    func testWeightStaysInsideTheFuselage() {
        // Fuselage runs from about -0.70 m to +0.30 m.
        XCTAssertEqual(Ballast.weightX(forCentreOfGravity: -0.015), 0.135, accuracy: 1e-9)
        XCTAssertEqual(Ballast.weightX(forCentreOfGravity: -0.075), -0.225, accuracy: 1e-9)
    }

    func testForwardIsNoseward() {
        XCTAssertGreaterThan(Ballast.weightX(forCentreOfGravity: -0.02),
                             Ballast.weightX(forCentreOfGravity: -0.06))
    }

    func testStabilityBands() {
        func s(_ cg: Double) -> Ballast.Stability {
            Ballast.stability(centreOfGravity: cg, departsAft: -0.065, porpoisesAft: -0.058)
        }
        XCTAssertEqual(s(-0.030), .steady)
        XCTAssertEqual(s(-0.055), .steady)
        XCTAssertEqual(s(-0.060), .twitchy)
        XCTAssertEqual(s(-0.070), .tumbles)
    }

    func testMeterFraction() {
        XCTAssertEqual(Ballast.meterFraction(staticMargin: 0.15, fullForwardMargin: 0.3), 0.5, accuracy: 1e-12)
        XCTAssertEqual(Ballast.meterFraction(staticMargin: -0.1, fullForwardMargin: 0.3), 0)
        XCTAssertEqual(Ballast.meterFraction(staticMargin: 0.4, fullForwardMargin: 0.3), 1)
    }
}
