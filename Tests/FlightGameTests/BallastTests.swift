import XCTest
@testable import FlightGame
import FlightCore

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

    func testReferenceBandsMatchTheMeasuredCliff() {
        // Same reading as the Python reference model (_validation): steady
        // through the middle, porpoising just aft of the best spot, then
        // tumbling.
        func s(_ ballast: Double) -> Ballast.Stability {
            HandsOff.stability(of: .reference, ballast: ballast)
        }
        XCTAssertEqual(s(-0.100), .tumbles)
        XCTAssertEqual(s(-0.060), .twitchy)
        XCTAssertEqual(s(-0.050), .steady)
        XCTAssertEqual(s(-0.030), .steady)
    }

    func testNoTailIsNeverSteady() {
        let tailless = PlaneBuild(tail: .none)
        XCTAssertFalse(HandsOff.bands(for: tailless).contains(.steady))
    }

    func testNoseWeightMovesTheSteadyStretchAft() throws {
        // Weight in the nose has to be balanced by sliding the ballast back.
        let plain = try XCTUnwrap(HandsOff.middleOfSteady(HandsOff.bands(for: .reference)))
        let heavy = try XCTUnwrap(HandsOff.middleOfSteady(
            HandsOff.bands(for: PlaneBuild(tail: .large, nose: .weight))))
        XCTAssertLessThan(heavy, plain)
    }

    func testReadingPicksTheNearestSample() {
        let bands = HandsOff.bands(for: .reference)
        XCTAssertEqual(bands.count, HandsOff.samples.count)
        XCTAssertEqual(HandsOff.samples.first!, Catalog.ballastRange.lowerBound, accuracy: 1e-12)
        XCTAssertEqual(HandsOff.samples.last!, Catalog.ballastRange.upperBound, accuracy: 1e-12)
        XCTAssertEqual(HandsOff.reading(bands, at: -0.0501), bands[16])
        XCTAssertEqual(HandsOff.reading(bands, at: 1), bands.last)
    }

    func testMeterFraction() {
        XCTAssertEqual(Ballast.meterFraction(staticMargin: 0.15, fullForwardMargin: 0.3), 0.5, accuracy: 1e-12)
        XCTAssertEqual(Ballast.meterFraction(staticMargin: -0.1, fullForwardMargin: 0.3), 0)
        XCTAssertEqual(Ballast.meterFraction(staticMargin: 0.4, fullForwardMargin: 0.3), 1)
    }
}
