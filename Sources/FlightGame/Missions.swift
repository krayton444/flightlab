import Foundation
import FlightCore

/// Something to do with a flight besides going far. Each asks something
/// different of the plane, so the parts he picks matter in a new way: the
/// strip wants a plane that comes down steeply, the drop wants one steady
/// enough to aim.
public enum Mission: String, Codable, CaseIterable, Sendable {
    /// Fly past the flags for stars: the original game.
    case distance
    /// Land gently on a short strip, well before a long glide would end.
    case strip
    /// Carry a package and drop it on a target.
    case drop

    public var title: String {
        switch self {
        case .distance: return "Fly far"
        case .strip: return "Land on the strip"
        case .drop: return "Drop the package"
        }
    }

    /// The goal, as the planning screen says it.
    public var hint: String {
        switch self {
        case .distance: return "Fly past the flags for stars"
        case .strip: return "Land gently on the strip"
        case .drop: return "Drop the package on the target"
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
}

/// The package: a small box hung under the wing. It is real weight, so the
/// glider flies faster carrying it, and lighter once it is gone; and once
/// dropped it falls like any box, with the glider's speed to start with and
/// air drag slowing it.
public enum Package {
    public static let mass = 0.20          // kg
    /// Where it hangs, body frame, metres from the airframe origin: under
    /// the wing, close to the best balance point, so it adds weight more
    /// than it shifts the balance.
    public static let x = -0.05
    public static let y = -0.07
    /// Drag coefficient times frontal area of a 10 cm box, m².
    public static let dragArea = 1.05 * 0.01

    /// The airframe with the package on.
    public static func carried(by airframe: Airframe) -> Airframe {
        var a = airframe
        let total = a.mass + mass
        let cgX = (a.mass * a.centreOfGravityX + mass * x) / total
        let cgY = (a.mass * a.centreOfGravityY + mass * y) / total
        // Parallel axis: the old CG and the package, each about the new CG.
        let dOld = (a.centreOfGravityX - cgX) * (a.centreOfGravityX - cgX)
            + (a.centreOfGravityY - cgY) * (a.centreOfGravityY - cgY)
        let dBox = (x - cgX) * (x - cgX) + (y - cgY) * (y - cgY)
        a.pitchInertia += a.mass * dOld + mass * dBox
        a.mass = total
        a.centreOfGravityX = cgX
        a.centreOfGravityY = cgY
        return a
    }

    /// The package's fall from release until it reaches the ground, one
    /// point every `step` seconds, world metres. Gravity and quadratic drag;
    /// RK4 isn't needed for a box that doesn't fly.
    public static func fall(fromX x0: Double, y y0: Double, velocityX vx0: Double, velocityY vy0: Double,
                            step: Double = 1.0 / 120.0) -> [PathPoint] {
        var x = x0, y = y0, vx = vx0, vy = vy0
        var points = [PathPoint(x: x, y: max(y, 0))]
        let k = 0.5 * Physics.airDensity * dragArea / mass
        while y > 0 && points.count < 6000 {
            let speed = (vx * vx + vy * vy).squareRoot()
            vx += -k * speed * vx * step
            vy += (-Physics.gravity - k * speed * vy) * step
            x += vx * step
            y += vy * step
            points.append(PathPoint(x: x, y: max(y, 0)))
        }
        return points
    }
}
