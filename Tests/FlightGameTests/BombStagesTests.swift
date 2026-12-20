import XCTest
import FlightCore
@testable import FlightGame

final class BombStagesTests: XCTestCase {
    private let loaded = Bomb.carried(by: Catalog.airframe(for: .reference, ballast: Catalog.ballastSweetSpot))

    /// Hands off from the stage's cliff, the first point on the flight where
    /// letting go lands the bomb on the target. Returns (release x, release
    /// height, impact x), metres.
    private func handsOffRelease(_ stage: BombStage, wind: Double = 0) -> (x: Double, y: Double, hit: Double)? {
        let sim = Simulator(airframe: loaded, windX: wind)
        var s = FlightState.launched(from: 0, stage.cliffHeight, speed: Catalog.launchSpeed, angle: 0)
        s.velocityX += wind
        var t = 0.0
        while s.y > 0 && t < 90 {
            s = sim.step(s, dt: Bomb.step).state
            t += Bomb.step
            let path = Bomb.fall(fromX: s.x, y: s.y, velocityX: s.velocityX, velocityY: s.velocityY, windX: wind)
            let i = stage.impactIndex(path, releaseTime: t)
            let hit = path[i]
            if hit.x >= stage.targetX(at: t + Double(i) * Bomb.step) {
                return (s.x, s.y, hit.x)
            }
        }
        return nil
    }

    func testWindMovesTheAirNotTheRules() {
        // A steady wind carries the whole flight along with the air: the
        // path through the air is the still-air path, shifted downwind by
        // wind times time. Exact, if the wind is honest.
        let wind = 4.0
        let still = Simulator(airframe: loaded)
        let windy = Simulator(airframe: loaded, windX: wind)
        var a = FlightState.launched(from: 0, 60, speed: Catalog.launchSpeed, angle: 0)
        var b = a
        b.velocityX += wind
        var t = 0.0
        for _ in 0 ..< 120 * 10 {
            let fa = still.step(a, dt: 1.0 / 120)
            let fb = windy.step(b, dt: 1.0 / 120)
            a = fa.state
            b = fb.state
            t += 1.0 / 120
            XCTAssertEqual(fb.angleOfAttack, fa.angleOfAttack, accuracy: 1e-6)
        }
        XCTAssertEqual(b.x - wind * t, a.x, accuracy: 1e-6)
        XCTAssertEqual(b.y, a.y, accuracy: 1e-6)
        XCTAssertEqual(b.pitch, a.pitch, accuracy: 1e-6)
    }

    func testTailwindGoesFartherHeadwindShorter() {
        // From the high cliff with the bomb on. Python reference: still air
        // about 712 m, 4 m/s tailwind about 856 m, headwind about 496 m.
        func landing(_ wind: Double) -> Double {
            let sim = Simulator(airframe: loaded, windX: wind)
            var s = FlightState.launched(from: 0, 60, speed: Catalog.launchSpeed, angle: 0)
            var steps = 0
            while s.y > 0 && steps < 120 * 120 {
                s = sim.step(s, dt: 1.0 / 120).state
                steps += 1
            }
            return s.x
        }
        let calm = landing(0), tail = landing(4), head = landing(-4)
        XCTAssertGreaterThan(tail, calm + 80)
        XCTAssertLessThan(head, calm - 80)
        // Still makes the target either way.
        XCTAssertGreaterThan(head, DropTarget.x + 100)
    }

    func testBombInWindDriftsALittle() {
        // The bomb is heavy and sleek: a wind moves it only a little on its
        // own. Dropped at 11 m/s from 50 m.
        let calm = Bomb.fall(fromX: 0, y: 50, velocityX: 11, velocityY: 0).last!.x
        let tail = Bomb.fall(fromX: 0, y: 50, velocityX: 11, velocityY: 0, windX: 4).last!.x
        let head = Bomb.fall(fromX: 0, y: 50, velocityX: 11, velocityY: 0, windX: -4).last!.x
        XCTAssertGreaterThan(tail, calm)
        XCTAssertLessThan(head, calm)
        XCTAssertLessThan(tail - calm, 1.0)
        XCTAssertEqual(Bomb.fall(fromX: 0, y: 50, velocityX: 11, velocityY: 0, windX: 0).last!.x, calm)
    }

    func testHigherCliffMeansEarlierDrop() {
        // Hands off at the best balance. Python reference: from 30 m let go
        // at about 131 m, 18 m up; from 50 m at about 121 m, 39 m up.
        let one = handsOffRelease(BombStage.number(1))!
        let two = handsOffRelease(BombStage.number(2))!
        XCTAssertEqual(one.x, 131, accuracy: 4)
        XCTAssertEqual(two.x, 121, accuracy: 4)
        XCTAssertGreaterThan(two.y, one.y + 15)
        let leadOne = one.hit - one.x, leadTwo = two.hit - two.x
        XCTAssertGreaterThan(leadTwo, leadOne + 8, "a longer fall carries farther")
    }

    func testTailwindNeedsEarlierDropThanHeadwind() {
        let stage = BombStage.number(3)
        XCTAssertTrue(stage.hasWind)
        let tail = handsOffRelease(stage, wind: stage.wind(tailwind: true))!
        let head = handsOffRelease(stage, wind: stage.wind(tailwind: false))!
        // Python reference: about 107 m and 134 m.
        XCTAssertLessThan(tail.x, head.x - 10)
        XCTAssertGreaterThan(tail.hit - tail.x, head.hit - head.x + 10)
    }

    func testTruckDrivesOnWhileTheBombFalls() {
        let stage = BombStage.number(4)
        XCTAssertTrue(stage.isTruck)
        XCTAssertEqual(stage.targetX(at: 0), Feet.toMetres(550), accuracy: 1e-6)
        XCTAssertEqual(stage.targetX(at: 10) - stage.targetX(at: 0), 40, accuracy: 1e-6)
        // Hands off, he catches it up. Python reference: let go at about
        // 225 m, 30 m up; the truck drives about 10 m while it falls.
        let release = handsOffRelease(stage)!
        XCTAssertEqual(release.x, 225, accuracy: 8)
        XCTAssertGreaterThan(release.y, 22)
    }

    func testTargetShapes() {
        let one = BombStage.number(1)
        XCTAssertTrue(one.contains(x: one.targetStartX, y: one.height - 0.05, time: 0))
        XCTAssertFalse(one.contains(x: one.targetStartX, y: one.height + 0.05, time: 0))
        XCTAssertFalse(one.contains(x: one.targetStartX + one.halfWidth + 0.1, y: 1, time: 0))
        // Stage 1's shed is bigger than the usual one.
        XCTAssertGreaterThan(one.height, BombStage.number(2).height)
        let truck = BombStage.number(4)
        XCTAssertTrue(truck.contains(x: truck.targetX(at: 5), y: 1, time: 5))
        XCTAssertFalse(truck.contains(x: truck.targetStartX, y: 1, time: 5), "it has driven off")
        // A hit on the target is always a three-star hit.
        for stage in BombStage.all {
            XCTAssertLessThanOrEqual(Feet.fromMetres(stage.halfWidth), stage.ringFeet[0], "stage \(stage.number)")
        }
    }

    func testStarsRideWithTheTruck() {
        let truck = BombStage.number(4)
        let t = 20.0
        XCTAssertEqual(truck.stars(impactX: truck.targetX(at: t), time: t), 3)
        // Where the truck started is long gone.
        XCTAssertEqual(truck.stars(impactX: truck.targetStartX, time: t), 0)
        // Let go right over the truck at its own speed, the bomb keeps pace
        // with it and goes off on its roof.
        let path = Bomb.fall(fromX: truck.targetX(at: t), y: 20, velocityX: truck.targetSpeed, velocityY: 0)
        let i = truck.impactIndex(path, releaseTime: t)
        XCTAssertEqual(path[i].y, BombStage.truckHeight, accuracy: 0.3)
    }

    func testBlast() {
        XCTAssertEqual(Blast.effect(distance: 2), .wrecked)
        XCTAssertEqual(Blast.effect(distance: 4.5), .rattled)
        XCTAssertEqual(Blast.effect(distance: 8), .clear)
        XCTAssertEqual(Blast.stars(3, after: .clear), 3)
        XCTAssertEqual(Blast.stars(3, after: .rattled), 2)
        XCTAssertEqual(Blast.stars(0, after: .rattled), 0)
        XCTAssertEqual(Blast.stars(3, after: .wrecked), 0)
        XCTAssertEqual(Blast.safeFeet, 20)
        // Hands off from stage 1 he lets go high enough to be clear of it.
        let one = handsOffRelease(BombStage.number(1))!
        XCTAssertGreaterThan(one.y, Blast.rattleRadius + 4)
    }

    func testStageProgress() {
        var p = StageProgress()
        XCTAssertTrue(p.isUnlocked(1))
        XCTAssertFalse(p.isUnlocked(2))
        XCTAssertNil(p.record(stage: 1, stars: 0))
        XCTAssertFalse(p.isUnlocked(2))
        XCTAssertEqual(p.record(stage: 1, stars: 2), 2)
        XCTAssertTrue(p.isUnlocked(2))
        // Already open: nothing new.
        XCTAssertNil(p.record(stage: 1, stars: 3))
        // A worse run doesn't lower the best.
        p.record(stage: 1, stars: 1)
        XCTAssertEqual(p.stars(for: 1), 3)
        XCTAssertEqual(p.highestUnlocked, 2)
        XCTAssertEqual(p.record(stage: 2, stars: 1), 3)
        XCTAssertEqual(p.record(stage: 3, stars: 1), 4)
        XCTAssertNil(p.record(stage: 4, stars: 3), "there's no stage 5")
        XCTAssertEqual(p.totalStars, 8)
        let data = try! JSONEncoder().encode(p)
        XCTAssertEqual(try! JSONDecoder().decode(StageProgress.self, from: data), p)
    }
}
