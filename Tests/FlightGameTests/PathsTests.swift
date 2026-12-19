import XCTest
@testable import FlightGame

final class PathsTests: XCTestCase {
    func testFeetRoundTrip() {
        XCTAssertEqual(Feet.fromMetres(30.48), 100, accuracy: 1e-9)
        XCTAssertEqual(Feet.toMetres(1000), 304.8, accuracy: 1e-9)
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
