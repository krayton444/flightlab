import XCTest
@testable import FlightGame

final class PredictionTests: XCTestCase {
    private let launch = PathPoint(x: 0, y: 30)

    private func line(to landing: Double) -> PredictedPath {
        var p = PredictedPath(start: launch)
        p.extend(to: PathPoint(x: landing, y: 0))
        return p
    }

    func testOnlyRunsForward() {
        var p = PredictedPath(start: launch)
        p.extend(to: PathPoint(x: 10, y: 28))
        p.extend(to: PathPoint(x: 6, y: 40))      // backwards: ignored
        p.extend(to: PathPoint(x: 10.2, y: 27))   // too close: ignored
        p.extend(to: PathPoint(x: 20, y: -5))     // below ground: clamped
        p.extend(to: PathPoint(x: 30, y: 4))      // already landed: ignored
        XCTAssertEqual(p.points.map(\.x), [0, 10, 20])
        XCTAssertEqual(p.end.y, 0)
        XCTAssertTrue(p.hasLanded)
    }

    func testLiftedInMidAirComesDownAtItsOwnSlope() {
        var p = PredictedPath(start: launch)
        p.extend(to: PathPoint(x: 100, y: 20))    // slope -0.1
        p.finish()
        XCTAssertEqual(p.end.y, 0)
        XCTAssertEqual(p.end.x, 300, accuracy: 1e-9)
    }

    func testLevelOrClimbingLineStillComesDown() {
        var p = PredictedPath(start: launch)
        p.extend(to: PathPoint(x: 50, y: 35))
        p.finish()
        XCTAssertEqual(p.end.x, 50 + 35 / 0.08, accuracy: 1e-9)
    }

    func testTooShortIsNotAPrediction() {
        var p = PredictedPath(start: launch)
        p.extend(to: PathPoint(x: 3, y: 30))
        XCTAssertFalse(p.isUsable)
        p.extend(to: PathPoint(x: 8, y: 30))
        XCTAssertTrue(p.isUsable)
    }

    func testHeightIsZeroPastTheEnd() {
        let path = [PathPoint(x: 0, y: 30), PathPoint(x: 100, y: 10)]
        XCTAssertEqual(PathMath.height(of: path, at: -5), 30)
        XCTAssertEqual(PathMath.height(of: path, at: 50), 20, accuracy: 1e-9)
        XCTAssertEqual(PathMath.height(of: path, at: 150), 0)
    }

    func testEnvelopeDropsBackwardsStretch() {
        let loop = [PathPoint(x: 0, y: 30), PathPoint(x: 5, y: 32), PathPoint(x: 4, y: 34),
                    PathPoint(x: 3, y: 31), PathPoint(x: 6, y: 29)]
        XCTAssertEqual(PathMath.forwardEnvelope(loop).map(\.x), [0, 5, 6])
    }

    func testPerfectGuessScoresThreeStars() {
        let flown = [PathPoint(x: 0, y: 30), PathPoint(x: 200, y: 12), PathPoint(x: 378, y: 0)]
        var p = PredictedPath(start: launch)
        p.extend(to: PathPoint(x: 200, y: 12))
        p.extend(to: PathPoint(x: 378, y: 0))
        let r = PredictionResult(predicted: p, flown: flown, launchHeight: 30)
        XCTAssertEqual(r.gap, 0, accuracy: 1e-9)
        XCTAssertEqual(r.stars, 3)
    }

    /// The same cases the thresholds were set from, on a straight glide.
    func testWrongDistanceCostsStars() {
        let flown = [PathPoint(x: 0, y: 30), PathPoint(x: 378, y: 0)]
        func stars(_ landing: Double) -> Int {
            PredictionResult(predicted: line(to: landing), flown: flown, launchHeight: 30).stars
        }
        XCTAssertEqual(stars(378), 3)
        XCTAssertEqual(stars(378 * 1.15), 3)
        XCTAssertEqual(stars(378 * 1.3), 2)
        XCTAssertEqual(stars(378 * 1.9), 1)
        XCTAssertEqual(stars(20), 0)
    }

    func testStarThresholds() {
        XCTAssertEqual(PredictionResult.stars(forGap: 0.0), 3)
        XCTAssertEqual(PredictionResult.stars(forGap: 0.07), 3)
        XCTAssertEqual(PredictionResult.stars(forGap: 0.1), 2)
        XCTAssertEqual(PredictionResult.stars(forGap: 0.2), 1)
        XCTAssertEqual(PredictionResult.stars(forGap: 0.3), 0)
    }
}
