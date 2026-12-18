import Foundation

// Game rules for the prediction step (M3). Pure arithmetic in world
// metres, kept apart from the flight model and from any UI framework so it
// runs under `swift test` on the command line. The app compiles these same
// sources into its own target.

/// A point on a path, in world metres: x along the ground from the cliff
/// edge, y up from the ground.
public struct PathPoint: Sendable, Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// Feet for the child-facing readouts. Everything underneath stays in
/// metres; this is only for what he reads.
public enum Feet {
    public static let metresPerFoot = 0.3048

    public static func fromMetres(_ metres: Double) -> Double { metres / metresPerFoot }
    public static func toMetres(_ feet: Double) -> Double { feet * metresPerFoot }
}

/// Where he thinks the glider will come down: one tap on the ground before
/// the throw. Distance along the ground from the cliff edge, in metres,
/// snapped to the nearest 10 ft so the number he reads is a round one.
public struct LandingGuess: Sendable, Equatable {
    public static let snapFeet = 10.0

    public let distance: Double

    /// `range` is the stretch of ground he can tap on, in metres. The guess
    /// is always a whole number of 10 ft steps, so at the ends it stops at
    /// the last step inside the range.
    public init(distance: Double, within range: ClosedRange<Double>) {
        let lowest = (Feet.fromMetres(range.lowerBound) / Self.snapFeet).rounded(.up)
        let highest = (Feet.fromMetres(range.upperBound) / Self.snapFeet).rounded(.down)
        let steps = (Feet.fromMetres(distance) / Self.snapFeet).rounded()
        self.distance = Feet.toMetres(min(max(steps, lowest), max(lowest, highest)) * Self.snapFeet)
    }

    public var feet: Double { Feet.fromMetres(distance) }
}

/// How close his tap came to where it actually landed.
public struct LandingResult: Sendable, Equatable {
    /// Where he guessed, in metres from the cliff edge.
    public let guess: Double
    /// Where it touched down, in metres from the cliff edge.
    public let flown: Double
    /// 0 to 3.
    public let stars: Int

    /// The miss is judged against how far it flew, so 30 m out on a 375 m
    /// glide counts the same as 8 m out on a 100 m one. Below this distance
    /// the yardstick stops shrinking, so a short crash isn't scored to the
    /// metre.
    public static let shortestYardstick = 100.0
    /// Largest miss, as a fraction of the yardstick, that still earns 3, 2
    /// and 1 stars. On the 378 m hands-off glide: within about 100 ft for
    /// 3, 200 ft for 2, 370 ft for 1.
    public static let starThresholds = [0.08, 0.16, 0.30]

    public init(guess: LandingGuess, flownDistance: Double) {
        self.guess = guess.distance
        flown = flownDistance
        stars = Self.stars(miss: abs(flownDistance - guess.distance), flown: flownDistance)
    }

    /// How far off the guess was, in metres.
    public var miss: Double { abs(flown - guess) }

    public static func stars(miss: Double, flown: Double) -> Int {
        let fraction = miss / max(abs(flown), shortestYardstick)
        return starThresholds.filter { fraction <= $0 }.count
    }
}

public enum PathMath {
    /// The path's height at distance `x`: its first point's height before
    /// it starts, and on the ground (0) once it has ended.
    public static func height(of path: [PathPoint], at x: Double) -> Double {
        guard let first = path.first else { return 0 }
        if x <= first.x { return first.y }
        for i in 1 ..< path.count {
            let a = path[i - 1], b = path[i]
            if x <= b.x {
                let span = b.x - a.x
                return span > 0 ? a.y + (b.y - a.y) * (x - a.x) / span : b.y
            }
        }
        return 0
    }

    /// The flown path as a height for every distance: keeps only points
    /// further along than any before, so a loop or a tumble that goes
    /// backwards for a moment doesn't fold the path over itself.
    public static func forwardEnvelope(_ path: [PathPoint]) -> [PathPoint] {
        var result: [PathPoint] = []
        for p in path where result.isEmpty || p.x > result[result.count - 1].x {
            result.append(PathPoint(x: p.x, y: max(0, p.y)))
        }
        return result
    }
}
