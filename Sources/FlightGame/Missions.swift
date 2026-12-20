import Foundation
import FlightCore

/// Something to do with a flight besides going far. Each asks something
/// different of the plane, so the parts he picks matter in a new way: the
/// strip wants a plane that comes down steeply, the bomb run wants one
/// steady enough to aim.
public enum Mission: String, Codable, CaseIterable, Sendable {
    /// Fly past the flags for stars: the original game.
    case distance
    /// Land gently on a short strip, well before a long glide would end.
    case strip
    /// Carry a bomb and drop it on a target. The raw value is still "drop",
    /// so a device that saved the old package mission keeps its choice.
    case drop

    public var title: String {
        switch self {
        case .distance: return "Fly far"
        case .strip: return "Land on the strip"
        case .drop: return "Bomb run"
        }
    }

    /// The goal, as the planning screen says it.
    public var hint: String {
        switch self {
        case .distance: return "Fly past the flags for stars"
        case .strip: return "Land gently on the strip"
        case .drop: return "Drop the bomb on the target"
        }
    }
}

/// The landing strip. A hands-off throw of the starting glider floats past
/// it (about 950 ft, Python reference); getting down on it takes a plane
/// that comes down steeply, or a push on the stick and a gentle flare.
public enum LandingStrip {
    public static let startFeet = 700.0
    public static let endFeet = 850.0
    /// Gentle landings this close to either end still earn a star.
    public static let nearFeet = 100.0

    public static var start: Double { Feet.toMetres(startFeet) }
    public static var end: Double { Feet.toMetres(endFeet) }

    /// Three stars for a gentle landing on the middle third of the strip,
    /// two anywhere on it, one for a gentle landing within `nearFeet` of it.
    /// A crash earns nothing, wherever it is.
    public static func stars(touchdownX x: Double, gentle: Bool) -> Int {
        guard gentle else { return 0 }
        let third = (end - start) / 3
        if x >= start + third && x <= end - third { return 3 }
        if x >= start && x <= end { return 2 }
        let near = Feet.toMetres(nearFeet)
        if x >= start - near && x <= end + near { return 1 }
        return 0
    }

    /// How far short (negative) or long (positive) of the strip, metres; 0 on it.
    public static func miss(touchdownX x: Double) -> Double {
        if x < start { return x - start }
        if x > end { return x - end }
        return 0
    }
}

/// The drop target: rings on the grass.
public enum DropTarget {
    public static let feet = 500.0
    public static var x: Double { Feet.toMetres(feet) }
    /// Ring radii, feet: three stars inside the first, and so on.
    public static let ringFeet: [Double] = [10, 25, 60]

    public static func stars(landingX x: Double) -> Int {
        let off = Feet.fromMetres(abs(x - Self.x))
        return ringFeet.filter { off <= $0 }.count
    }

    /// The old shed standing on the target, metres: half its width and the
    /// height of its walls and roof ridge. It sits inside the three-star ring.
    public static let shedHalfWidth = 2.0
    public static let shedWallHeight = 2.8
    public static let shedRidgeHeight = 4.0

    /// Whether a point is inside the shed: its walls, or under its roof.
    public static func insideShed(x px: Double, y py: Double) -> Bool {
        let dx = abs(px - x)
        guard dx <= shedHalfWidth, py >= 0 else { return false }
        let roofTop = shedRidgeHeight - (shedRidgeHeight - shedWallHeight) * dx / shedHalfWidth
        return py <= roofTop
    }

    /// What the shed does when the bomb goes off, by how many stars it earned.
    public enum Reaction: Int, Sendable {
        /// Too far off to touch it.
        case none
        /// It rocks on its footings and gets scorched.
        case rocked
        /// The roof is blown off and the near wall knocked down.
        case roofOff
        /// Flattened: the walls go flying and it ends as a smoking pile.
        case flattened
    }

    public static func reaction(stars: Int) -> Reaction {
        switch stars {
        case 3...: return .flattened
        case 2: return .roofOff
        case 1: return .rocked
        default: return .none
        }
    }
}

/// The bomb: a finned practice bomb hung under the wing, a third of the
/// starting glider's weight. It is real weight, so the glider flies faster
/// and steadier carrying it, and a good deal lighter once it is gone. Let go,
/// it falls like any bomb: with the glider's speed to start with, and so
/// little drag that it keeps nearly all of it. That is the lesson: it lands
/// well ahead of where he let it go, so he has to let go early.
public enum Bomb {
    public static let mass = 0.50          // kg
    /// Where it hangs, body frame, metres from the airframe origin: under
    /// the wing, close to the best balance point, so it adds weight more
    /// than it shifts the balance.
    public static let x = -0.05
    public static let y = -0.08
    /// Body length and diameter, metres, for the drawing.
    public static let length = 0.24
    public static let diameter = 0.06
    /// Drag coefficient times frontal area: a streamlined finned body,
    /// Cd about 0.15 on a 6 cm circle, m².
    public static let dragArea = 0.15 * Double.pi * 0.03 * 0.03
    /// Time between points of `fall`, seconds; the same as the flight's step.
    public static let step = 1.0 / 120.0

    /// The airframe with the bomb on.
    public static func carried(by airframe: Airframe) -> Airframe {
        var a = airframe
        let total = a.mass + mass
        let cgX = (a.mass * a.centreOfGravityX + mass * x) / total
        let cgY = (a.mass * a.centreOfGravityY + mass * y) / total
        // Parallel axis: the old CG and the bomb, each about the new CG.
        let dOld = (a.centreOfGravityX - cgX) * (a.centreOfGravityX - cgX)
            + (a.centreOfGravityY - cgY) * (a.centreOfGravityY - cgY)
        let dBomb = (x - cgX) * (x - cgX) + (y - cgY) * (y - cgY)
        a.pitchInertia += a.mass * dOld + mass * dBomb
        a.mass = total
        a.centreOfGravityX = cgX
        a.centreOfGravityY = cgY
        return a
    }

    /// The bomb's fall from release until it reaches the ground, one point
    /// every `step` seconds, world metres. Gravity and quadratic drag; RK4
    /// isn't needed for something that doesn't fly. The last point is on
    /// the ground, where the falling line crosses it.
    /// `windX` is the wind along the ground, m/s, as in `Simulator`: the
    /// drag is against the air, so a wind nudges the bomb too, though it is
    /// too heavy and sleek for much of that. Most of what a wind does to a
    /// drop it has already done to the plane's speed over the ground.
    public static func fall(fromX x0: Double, y y0: Double, velocityX vx0: Double, velocityY vy0: Double,
                            windX: Double = 0, step: Double = step) -> [PathPoint] {
        var x = x0, y = y0, vx = vx0, vy = vy0
        var points = [PathPoint(x: x, y: max(y, 0))]
        let k = 0.5 * Physics.airDensity * dragArea / mass
        while y > 0 && points.count < 6000 {
            let airVx = vx - windX
            let speed = (airVx * airVx + vy * vy).squareRoot()
            let lastX = x, lastY = y
            vx += -k * speed * airVx * step
            vy += (-Physics.gravity - k * speed * vy) * step
            x += vx * step
            y += vy * step
            if y <= 0 {
                // Back up to where the line meets the ground.
                let f = lastY / (lastY - y)
                x = lastX + (x - lastX) * f
            }
            points.append(PathPoint(x: x, y: max(y, 0)))
        }
        return points
    }

    /// Where on its fall the bomb hits something: the first point inside
    /// the shed, or the ground at the end.
    public static func impactIndex(_ path: [PathPoint]) -> Int {
        path.firstIndex { DropTarget.insideShed(x: $0.x, y: $0.y) } ?? max(path.count - 1, 0)
    }

    /// How long a fall takes, seconds, from its points.
    public static func fallTime(_ path: [PathPoint], step: Double = step) -> Double {
        Double(max(path.count - 1, 0)) * step
    }
}
