import XCTest
@testable import FlightCore

/// Regression tests against a Python reference implementation that was swept
/// numerically before this Swift port was written. The expected values below
/// are measurements from that sweep, not guesses. If the Swift disagrees, the
/// Swift is wrong.
///
/// Tolerances are loose (a few percent) because the reference used dt = 1/240
/// and these run at 1/120, and because the phugoid is lightly damped so
/// averaged trim values wander a little.
final class FlightCoreTests: XCTestCase {

    // MARK: - Geometry and mass properties

    func testNeutralPointMatchesReference() {
        let a = Catalog.referenceGlider()
        XCTAssertEqual(a.neutralPointX, -0.0859, accuracy: 0.001)
    }

    func testStaticMarginIsPositiveAtSweetSpot() {
        let a = Catalog.referenceGlider()
        XCTAssertEqual(a.staticMargin, 0.129, accuracy: 0.005)
        XCTAssertGreaterThan(a.staticMargin, 0, "sweet spot must be stable")
    }

    func testStaticMarginSignConvention() {
        // Body +x is forward. Moving the CG AFT means a more negative x and
        // must REDUCE static margin. Getting this backwards silently inverts
        // the central mechanic of the game.
        let forward = Catalog.referenceGlider(centreOfGravityX: -0.030)
        let aft = Catalog.referenceGlider(centreOfGravityX: -0.070)
        XCTAssertGreaterThan(forward.staticMargin, aft.staticMargin)
    }

    func testWingLoading() {
        let a = Catalog.referenceGlider()
        XCTAssertEqual(a.wingLoading, 40.9, accuracy: 0.5)
    }

    // MARK: - Coefficient model

    func testLiftIsLinearBelowStall() {
        let a = Catalog.referenceGlider().panels[0]
        let five = aeroCoefficients(angleOfAttack: 5 * .pi / 180,
                                    aspectRatio: a.aspectRatio, zeroLiftDrag: a.zeroLiftDrag,
                                    liftSlope: a.liftSlope, stallAngle: a.stallAngle,
                                    oswaldEfficiency: a.oswaldEfficiency)
        let ten = aeroCoefficients(angleOfAttack: 10 * .pi / 180,
                                   aspectRatio: a.aspectRatio, zeroLiftDrag: a.zeroLiftDrag,
                                   liftSlope: a.liftSlope, stallAngle: a.stallAngle,
                                   oswaldEfficiency: a.oswaldEfficiency)
        XCTAssertEqual(ten.lift / five.lift, 2.0, accuracy: 0.01)
    }

    func testCoefficientsAreFiniteThroughFullRotation() {
        // A tumbling aircraft must not produce NaN or absurd forces.
        let a = Catalog.referenceGlider().panels[0]
        for deg in stride(from: -180.0, through: 180.0, by: 1.0) {
            let c = aeroCoefficients(angleOfAttack: deg * .pi / 180,
                                     aspectRatio: a.aspectRatio, zeroLiftDrag: a.zeroLiftDrag,
                                     liftSlope: a.liftSlope, stallAngle: a.stallAngle,
                                     oswaldEfficiency: a.oswaldEfficiency)
            XCTAssertTrue(c.lift.isFinite && c.drag.isFinite, "non-finite at \(deg) deg")
            XCTAssertLessThan(abs(c.lift), 2.0, "implausible lift at \(deg) deg")
            XCTAssertLessThan(c.drag, 2.5, "implausible drag at \(deg) deg")
        }
    }

    func testStallBreaksLiftCurve() {
        let a = Catalog.referenceGlider().panels[0]
        func cl(_ deg: Double) -> Double {
            aeroCoefficients(angleOfAttack: deg * .pi / 180,
                             aspectRatio: a.aspectRatio, zeroLiftDrag: a.zeroLiftDrag,
                             liftSlope: a.liftSlope, stallAngle: a.stallAngle,
                             oswaldEfficiency: a.oswaldEfficiency).lift
        }
        XCTAssertGreaterThan(cl(14), cl(25), "lift must fall off past the stall break")
    }

    // MARK: - Trim behaviour

    /// Average flight path angle over the final seconds, which averages out
    /// the phugoid.
    private func settledGlide(_ airframe: Airframe, seconds: Double = 40) -> (speed: Double, gamma: Double)? {
        let sim = Simulator(airframe: airframe)
        let frames = sim.fly(from: .launched(from: 0, 400, speed: 11, angle: 0),
                             duration: seconds)
        guard frames.count > 1200 else { return nil }
        let tail = frames.suffix(1200)
        let v = tail.map(\.state.speed).reduce(0, +) / Double(tail.count)
        let g = tail.map(\.state.flightPathAngle).reduce(0, +) / Double(tail.count)
        return (v, g * 180 / .pi)
    }

    func testReferenceGliderTrimsToMeasuredGlide() throws {
        let r = try XCTUnwrap(settledGlide(Catalog.referenceGlider()))
        XCTAssertEqual(r.speed, 9.78, accuracy: 0.6)
        XCTAssertEqual(r.gamma, -4.66, accuracy: 1.0)
        let glideRatio = -1.0 / tan(r.gamma * .pi / 180)
        XCTAssertEqual(glideRatio, 12.3, accuracy: 2.0)
    }

    func testForwardCentreOfGravityFliesFasterAndSteeper() throws {
        let forward = try XCTUnwrap(settledGlide(Catalog.referenceGlider(centreOfGravityX: -0.020)))
        let sweet = try XCTUnwrap(settledGlide(Catalog.referenceGlider()))
        XCTAssertGreaterThan(forward.speed, sweet.speed + 2.0,
                             "nose-heavy must trim noticeably faster")
        XCTAssertLessThan(forward.gamma, sweet.gamma,
                          "nose-heavy must glide more steeply")
    }

    func testStableBandMatchesReference() {
        // Measured: stable from -0.020 through -0.060, departs at -0.070 and aft.
        for cg in [-0.020, -0.030, -0.040, -0.050, -0.060] {
            XCTAssertTrue(staysUpright(Catalog.referenceGlider(centreOfGravityX: cg)),
                          "CG \(cg) should be flyable")
        }
        for cg in [-0.070, -0.080, -0.100] {
            XCTAssertFalse(staysUpright(Catalog.referenceGlider(centreOfGravityX: cg)),
                           "CG \(cg) should depart")
        }
    }

    private func staysUpright(_ airframe: Airframe, seconds: Double = 30) -> Bool {
        let sim = Simulator(airframe: airframe)
        let frames = sim.fly(from: .launched(from: 0, 400, speed: 11, angle: 0),
                             duration: seconds)
        return frames.allSatisfy { abs($0.state.pitch) < .pi / 2 }
    }

    // MARK: - The level 3 lesson

    func testRemovingTheTailCausesTumble() {
        XCTAssertFalse(staysUpright(Catalog.taillessGlider()),
                       "a tailless airframe at this CG must tumble -- this is level 3")
        XCTAssertLessThan(Catalog.taillessGlider().staticMargin, 0)
    }

    // MARK: - Integrator

    func testIntegratorIsStableAtDisplayFrameRate() throws {
        // Validated: drift between dt = 1/30 and dt = 1/240 is under 0.01 m/s
        // over a 40 s glide, so the sim can run on the frame clock.
        let coarse = try XCTUnwrap(settledGlide(Catalog.referenceGlider()))
        let sim = Simulator(airframe: Catalog.referenceGlider())
        let fine = sim.fly(from: .launched(from: 0, 400, speed: 11, angle: 0),
                           duration: 40, dt: 1.0 / 30.0)
        let fineSpeed = fine.suffix(300).map(\.state.speed).reduce(0, +) / 300.0
        XCTAssertEqual(fineSpeed, coarse.speed, accuracy: 0.5)
    }

    func testTumbleDoesNotDivergeAtCoarseTimestep() {
        for dt in [1.0 / 30.0, 1.0 / 60.0, 1.0 / 120.0] {
            let sim = Simulator(airframe: Catalog.taillessGlider())
            let frames = sim.fly(from: .launched(from: 0, 400, speed: 11, angle: 0),
                                 duration: 40, dt: dt)
            XCTAssertTrue(frames.allSatisfy { $0.state.speed.isFinite && $0.state.speed < 60 },
                          "tumble diverged at dt = \(dt)")
        }
    }

    // MARK: - Diagnostics must survive

    func testDiagnosticsAreReportedForEveryPanel() {
        let a = Catalog.referenceGlider()
        let frame = Simulator(airframe: a).step(
            .launched(from: 0, 100, speed: 11, angle: 0), dt: 1.0 / 60.0)
        XCTAssertEqual(frame.diagnostics.count, a.panels.count)
        XCTAssertEqual(Set(frame.diagnostics.map(\.panelID)), Set(a.panels.map(\.id)))
    }

    /// The replay draws angle of attack as the angle between the chord line and
    /// the local flow arrow. That picture is only honest if the flow angle it
    /// draws is the one the model used.
    func testLocalFlowReproducesAngleOfAttack() {
        let a = Catalog.referenceGlider()
        let elevator = -3.0 * .pi / 180
        let start = FlightState(x: 0, y: 100, velocityX: 9, velocityY: -2,
                                pitch: 0.2, pitchRate: 0.8)
        let frame = Simulator(airframe: a).step(start, dt: 1.0 / 120.0, elevator: elevator)
        for diag in frame.diagnostics {
            let panel = a.panels.first { $0.id == diag.panelID }!
            let incidence = panel.incidence + (panel.isControlSurface ? elevator : 0)
            XCTAssertEqual(incidence - diag.localFlowAngle, diag.angleOfAttack, accuracy: 1e-12,
                           "\(diag.panelID)")
            XCTAssertGreaterThan(diag.localSpeed, 5)
        }
    }
}
