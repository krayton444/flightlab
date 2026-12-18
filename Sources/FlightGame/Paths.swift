import Foundation

// Paths and distances in world metres, kept apart from any UI framework so
// they run under `swift test` on the command line. The app compiles these
// same sources into its own target.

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
