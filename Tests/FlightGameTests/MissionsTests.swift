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

    func testBombAddsWeightNearTheBalancePoint() {
        let base = Catalog.airframe(for: .reference, ballast: Catalog.ballastSweetSpot)
        let loaded = Bomb.carried(by: base)
        XCTAssertEqual(loaded.mass, base.mass + Bomb.mass, accuracy: 1e-12)
        // A third of the glider's weight: a real load, not a token.
        XCTAssertGreaterThanOrEqual(Bomb.mass, base.mass / 3)
        // Under the wing near the best balance: the balance point barely moves.
        XCTAssertLessThan(abs(loaded.centreOfGravityX - base.centreOfGravityX), 0.002)
        XCTAssertGreaterThan(loaded.pitchInertia, base.pitchInertia)
        // Still stable with it on.
        XCTAssertGreaterThan(loaded.staticMargin, 0)
    }

    func testBombCarriesItsForwardSpeed() {
        // Dropped level at 10 m/s from 15 m: without air it would land
        // 10 * sqrt(2 * 15 / 9.81) = 17.49 m on. A streamlined bomb loses
        // only a few centimetres to drag, so it lands far ahead of where it
        // was let go, not under it.
        let path = Bomb.fall(fromX: 0, y: 15, velocityX: 10, velocityY: 0)
        let landing = path.last!
        XCTAssertEqual(landing.y, 0)
        XCTAssertLessThan(landing.x, 17.49)
        XCTAssertEqual(landing.x, 17.4, accuracy: 0.1)
        XCTAssertEqual(Bomb.fallTime(path), (2 * 15 / 9.81).squareRoot(), accuracy: 0.02)
    }

    func testHeavierLoadedGliderStillFlies() {
        // Hands off from the cliff at the best balance, carrying the bomb:
        // it should glide down steadily, not tumble.
        let sim = Simulator(airframe: Bomb.carried(by: Catalog.airframe(for: .reference,
                                                                        ballast: Catalog.ballastSweetSpot)))
        var state = FlightState.launched(from: 0, Catalog.launchAltitude, speed: Catalog.launchSpeed, angle: 0)
        var steps = 0
        while state.y > 0 && steps < 120 * 60 {
            state = sim.step(state, dt: 1.0 / 120.0, elevator: 0).state
            XCTAssertLessThan(abs(state.pitch), 0.5, "pitch ran away at step \(steps)")
            steps += 1
        }
        // Python reference: lands about 354 m out after about 31 s.
        XCTAssertGreaterThan(state.x, 250)
    }

    func testShedReactsByStars() {
        XCTAssertEqual(DropTarget.reaction(stars: 0), .none)
        XCTAssertEqual(DropTarget.reaction(stars: 1), .rocked)
        XCTAssertEqual(DropTarget.reaction(stars: 2), .roofOff)
        XCTAssertEqual(DropTarget.reaction(stars: 3), .flattened)
        // The shed fits inside the three-star ring, so hitting it is a direct hit.
        XCTAssertLessThanOrEqual(Feet.fromMetres(DropTarget.shedHalfWidth), DropTarget.ringFeet[0])
    }

    func testBombGoesOffWhereItHitsTheShed() {
        // Falling straight onto the roof: it goes off on the ridge, not the floor.
        let onRoof = Bomb.fall(fromX: DropTarget.x, y: 15, velocityX: 0, velocityY: 0)
        let hit = onRoof[Bomb.impactIndex(onRoof)]
        XCTAssertEqual(hit.y, DropTarget.shedRidgeHeight, accuracy: 0.2)
        XCTAssertTrue(DropTarget.insideShed(x: hit.x, y: hit.y))
        // Well short of it: the ground.
        let short = Bomb.fall(fromX: 0, y: 15, velocityX: 10, velocityY: 0)
        XCTAssertEqual(Bomb.impactIndex(short), short.count - 1)
        XCTAssertFalse(DropTarget.insideShed(x: DropTarget.x + 2.5, y: 1))
        XCTAssertFalse(DropTarget.insideShed(x: DropTarget.x + 1.9, y: 3.9))
    }
}
