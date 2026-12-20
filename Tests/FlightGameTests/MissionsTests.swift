import XCTest
import FlightCore
@testable import FlightGame

final class MissionsTests: XCTestCase {
    func testStripStars() {
        let mid = 0.5 * (LandingStrip.start + LandingStrip.end)
        XCTAssertEqual(LandingStrip.stars(touchdownX: mid, gentle: true), 3)
        XCTAssertEqual(LandingStrip.stars(touchdownX: LandingStrip.start + 0.5, gentle: true), 2)
        XCTAssertEqual(LandingStrip.stars(touchdownX: LandingStrip.end + 10, gentle: true), 1)
        XCTAssertEqual(LandingStrip.stars(touchdownX: LandingStrip.end + 40, gentle: true), 0)
        // A crash on the strip earns nothing.
        XCTAssertEqual(LandingStrip.stars(touchdownX: mid, gentle: false), 0)
        XCTAssertEqual(LandingStrip.miss(touchdownX: mid), 0)
        XCTAssertLessThan(LandingStrip.miss(touchdownX: LandingStrip.start - 5), 0)
    }

    func testDropStars() {
        XCTAssertEqual(DropTarget.stars(landingX: DropTarget.x), 3)
        XCTAssertEqual(DropTarget.stars(landingX: DropTarget.x + Feet.toMetres(20)), 2)
        XCTAssertEqual(DropTarget.stars(landingX: DropTarget.x - Feet.toMetres(50)), 1)
        XCTAssertEqual(DropTarget.stars(landingX: DropTarget.x + Feet.toMetres(80)), 0)
    }

    func testPackageAddsWeightNearTheBalancePoint() {
        let base = Catalog.airframe(for: .reference, ballast: Catalog.ballastSweetSpot)
        let loaded = Package.carried(by: base)
        XCTAssertEqual(loaded.mass, base.mass + Package.mass, accuracy: 1e-12)
        // Under the wing near the best balance: the balance point barely moves.
        XCTAssertLessThan(abs(loaded.centreOfGravityX - base.centreOfGravityX), 0.002)
        XCTAssertGreaterThan(loaded.pitchInertia, base.pitchInertia)
    }

    func testPackageFallsForwardAndSlowsDown() {
        // Dropped level at 10 m/s from 15 m: without air it would land
        // 10 * sqrt(2 * 15 / 9.81) = 17.5 m on; drag on a light box takes
        // off a few metres (about 14.3 m, by hand).
        let path = Package.fall(fromX: 0, y: 15, velocityX: 10, velocityY: 0)
        let landing = path.last!
        XCTAssertEqual(landing.y, 0)
        XCTAssertLessThan(landing.x, 17.5)
        XCTAssertEqual(landing.x, 14.3, accuracy: 0.3)
    }
}
