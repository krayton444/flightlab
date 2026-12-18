import XCTest
@testable import FlightGame

final class PredictionTests: XCTestCase {
    private let course = 0.0 ... 420.0

    func testGuessSnapsToTenFeet() {
        let g = LandingGuess(distance: 100, within: course)   // 328.08 ft
        XCTAssertEqual(g.feet, 330, accuracy: 1e-9)
        XCTAssertEqual(g.distance, 330 * 0.3048, accuracy: 1e-9)
    }

    /// 10 ft, not 5: 102 m is 334.6 ft.
    func testGuessSnapsToTheNearestTenNotFive() {
        XCTAssertEqual(LandingGuess(distance: 102, within: course).feet, 330, accuracy: 1e-9)
        XCTAssertEqual(LandingGuess(distance: 103, within: course).feet, 340, accuracy: 1e-9)
    }

    /// At either end the guess stops at the last 10 ft step on the course:
    /// 420 m is 1,377.95 ft, so the far end is 1,370 ft.
    func testGuessStaysOnTheCourse() {
        XCTAssertEqual(LandingGuess(distance: -15, within: course).distance, 0)
        let far = LandingGuess(distance: 900, within: course)
        XCTAssertEqual(far.feet, 1370, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(far.distance, 420)
        XCTAssertEqual(LandingGuess(distance: 419.9, within: course).feet, 1370, accuracy: 1e-9)
    }

    func testEveryGuessIsAWholeTenFeet() {
        for metres in stride(from: -20.0, through: 440, by: 0.37) {
            let feet = LandingGuess(distance: metres, within: course).feet
            XCTAssertEqual(feet / 10, (feet / 10).rounded(), accuracy: 1e-9, "at \(metres) m")
        }
    }

    func testFeetRoundTrip() {
        XCTAssertEqual(Feet.fromMetres(30.48), 100, accuracy: 1e-9)
        XCTAssertEqual(Feet.toMetres(1000), 304.8, accuracy: 1e-9)
    }

    func testSpotOnScoresThreeStars() {
        let r = LandingResult(guess: LandingGuess(distance: 378, within: course), flownDistance: 378)
        XCTAssertLessThan(r.miss, Feet.toMetres(5))
        XCTAssertEqual(r.stars, 3)
    }

    /// On the 378 m hands-off glide.
    func testMissingByMoreCostsStars() {
        func stars(_ guess: Double) -> Int {
            LandingResult(guess: LandingGuess(distance: guess, within: course), flownDistance: 378).stars
        }
        XCTAssertEqual(stars(378 + 25), 3)
        XCTAssertEqual(stars(378 - 50), 2)
        XCTAssertEqual(stars(378 - 100), 1)
        XCTAssertEqual(stars(150), 0)
    }

    /// Too long counts as much as too short, and the miss is never negative.
    func testOvershootCostsStarsToo() {
        func result(_ guess: Double) -> LandingResult {
            LandingResult(guess: LandingGuess(distance: guess, within: course), flownDistance: 59)
        }
        XCTAssertEqual(result(410).stars, 0)
        XCTAssertGreaterThan(result(410).miss, 340)
        XCTAssertEqual(result(59 + 12).stars, 2)
        XCTAssertEqual(result(59 + 12).miss, result(59 - 12).miss, accuracy: Feet.toMetres(10))
        for guess in stride(from: 0.0, through: 420, by: 7) {
            XCTAssertGreaterThanOrEqual(result(guess).miss, 0)
        }
    }

    /// Each line, from just inside and just outside, on a 200 m flight.
    func testStarThresholds() {
        func stars(_ fraction: Double) -> Int { LandingResult.stars(miss: fraction * 200, flown: 200) }
        XCTAssertEqual(stars(0.079), 3)
        XCTAssertEqual(stars(0.081), 2)
        XCTAssertEqual(stars(0.159), 2)
        XCTAssertEqual(stars(0.161), 1)
        XCTAssertEqual(stars(0.299), 1)
        XCTAssertEqual(stars(0.301), 0)
    }

    /// A short crash is judged against 100 m, not against its own few metres.
    func testShortFlightUsesTheShortestYardstick() {
        XCTAssertEqual(LandingResult.stars(miss: 7, flown: 20), 3)
        XCTAssertEqual(LandingResult.stars(miss: 15, flown: 20), 2)
        XCTAssertEqual(LandingResult.stars(miss: 40, flown: 20), 0)
        // Exactly 100 m, not more: 8.5 m out is past the 3-star line.
        XCTAssertEqual(LandingResult.stars(miss: 7.9, flown: 50), 3)
        XCTAssertEqual(LandingResult.stars(miss: 8.5, flown: 50), 2)
        XCTAssertEqual(LandingResult.stars(miss: 8.5, flown: 100), 2)
        XCTAssertEqual(LandingResult.stars(miss: 8.5, flown: 120), 3)
    }

    func testEnvelopeDropsBackwardsStretch() {
        let loop = [PathPoint(x: 0, y: 30), PathPoint(x: 5, y: 32), PathPoint(x: 4, y: 34),
                    PathPoint(x: 3, y: 31), PathPoint(x: 6, y: 29)]
        XCTAssertEqual(PathMath.forwardEnvelope(loop).map(\.x), [0, 5, 6])
    }

    func testHeightIsZeroPastTheEnd() {
        let path = [PathPoint(x: 0, y: 30), PathPoint(x: 100, y: 10)]
        XCTAssertEqual(PathMath.height(of: path, at: -5), 30)
        XCTAssertEqual(PathMath.height(of: path, at: 50), 20, accuracy: 1e-9)
        XCTAssertEqual(PathMath.height(of: path, at: 150), 0)
    }
}
