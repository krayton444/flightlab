import XCTest
@testable import FlightCore

final class PlaneBuildTests: XCTestCase {
    func testReferenceBuildIsTheReferenceGlider() {
        for ballast in [-0.12, -0.055, -0.02] {
            let built = Catalog.airframe(for: .reference, ballast: ballast)
            let reference = Catalog.referenceGlider(centreOfGravityX: ballast)
            XCTAssertEqual(built.mass, reference.mass, accuracy: 1e-12)
            XCTAssertEqual(built.centreOfGravityX, reference.centreOfGravityX, accuracy: 1e-12)
            XCTAssertEqual(built.pitchInertia, reference.pitchInertia, accuracy: 1e-12)
            XCTAssertEqual(built.neutralPointX, reference.neutralPointX, accuracy: 1e-12)
            XCTAssertEqual(built.thrust, 0)
            XCTAssertEqual(built.panels.count, reference.panels.count)
            for (a, b) in zip(built.panels, reference.panels) {
                XCTAssertEqual(a.role, b.role)
                XCTAssertEqual(a.x, b.x, accuracy: 1e-12)
                XCTAssertEqual(a.area, b.area, accuracy: 1e-12)
                XCTAssertEqual(a.incidence, b.incidence, accuracy: 1e-12)
            }
        }
    }

    func testNoseWeightMovesTheCentreOfGravityForward() {
        let plain = Catalog.airframe(for: .reference, ballast: -0.055)
        let heavy = Catalog.airframe(for: PlaneBuild(nose: .weight), ballast: -0.055)
        XCTAssertGreaterThan(heavy.centreOfGravityX, plain.centreOfGravityX)
        XCTAssertEqual(heavy.mass, plain.mass + 0.25, accuracy: 1e-12)
        XCTAssertGreaterThan(heavy.staticMargin, plain.staticMargin)
    }

    func testBiggerTailMovesTheNeutralPointAft() {
        let small = Catalog.airframe(for: .reference, ballast: -0.055)
        let large = Catalog.airframe(for: PlaneBuild(tail: .large), ballast: -0.055)
        XCTAssertLessThan(large.neutralPointX, small.neutralPointX)
    }

    func testShortBodyBringsTheTailIn() {
        let short = Catalog.airframe(for: PlaneBuild(body: .short), ballast: -0.055)
        let tail = short.panels.first { $0.role == .tail }
        XCTAssertEqual(tail?.x ?? 0, -0.55, accuracy: 1e-12)
        // A shorter tail arm is a weaker tail: less margin at the same CG.
        let long = Catalog.airframe(for: .reference, ballast: -0.055)
        XCTAssertGreaterThan(short.neutralPointX, long.neutralPointX)
    }

    func testNoTailMeansNoTailPanel() {
        let a = Catalog.airframe(for: PlaneBuild(tail: .none), ballast: -0.055)
        XCTAssertFalse(a.panels.contains { $0.role == .tail })
        XCTAssertLessThan(a.staticMargin, 0)
    }

    func testPropellerHasThrust() {
        let a = Catalog.airframe(for: PlaneBuild(nose: .propeller), ballast: -0.055)
        XCTAssertEqual(a.thrust, Catalog.thrust(of: .propeller))
    }

    func testBiggerWingStallsSlower() {
        let small = Catalog.airframe(for: PlaneBuild(wing: .small), ballast: -0.055)
        let large = Catalog.airframe(for: PlaneBuild(wing: .large), ballast: -0.055)
        XCTAssertLessThan(large.stallSpeed, small.stallSpeed)
    }

    func testBuildRoundTripsThroughJSON() throws {
        let build = PlaneBuild(wing: .large, tail: .none, body: .short, nose: .propeller)
        let data = try JSONEncoder().encode(build)
        XCTAssertEqual(try JSONDecoder().decode(PlaneBuild.self, from: data), build)
    }

    func testGentleTouchdown() {
        XCTAssertTrue(Touchdown.isGentle(sinkRate: 1.5, pitch: 0.05, speed: 10))
        XCTAssertFalse(Touchdown.isGentle(sinkRate: 3.0, pitch: 0.05, speed: 10))
        XCTAssertFalse(Touchdown.isGentle(sinkRate: 1.5, pitch: 0.5, speed: 10))
        XCTAssertFalse(Touchdown.isGentle(sinkRate: 1.5, pitch: 0.05, speed: 17))
    }
}
