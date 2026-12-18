import XCTest
@testable import FlightGame

final class PredictionTests: XCTestCase {
    private let course = 0.0 ... 420.0

    func testGuessSnapsToTenFeet() {
        let g = LandingGuess(distance: 100, within: course)   // 328.08 ft
        XCTAssertEqual(g.feet, 330, accuracy: 1e-9)
        XCTAssertEqual(g.distance, 330 * 0.3048, accuracy: 1e-9)
    }

    func testGuessStaysOnTheCourse() {
        XCTAssertEqual(LandingGuess(distance: -15, within: course).distance, 0)
        XCTAssertEqual(LandingGuess(distance: 900, within: course).distance, 420)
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

    /// A short crash is judged against 100 m, not against its own few metres.
    func testShortFlightUsesTheShortestYardstick() {
        XCTAssertEqual(LandingResult.stars(miss: 7, flown: 20), 3)
        XCTAssertEqual(LandingResult.stars(miss: 15, flown: 20), 2)
        XCTAssertEqual(LandingResult.stars(miss: 40, flown: 20), 0)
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
