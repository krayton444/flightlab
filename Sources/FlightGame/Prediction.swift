import Foundation

// Game rules for the prediction step (M3). Pure arithmetic on paths in world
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

/// The line he drags before launch: where he thinks the glider will go.
///
/// It always starts at the launch point and only ever runs forward, so it is
/// a height for every distance, which is what gets compared with the flight.
/// A finger that wanders backwards is ignored rather than corrected.
public struct PredictedPath: Sendable, Equatable {
    /// Points closer together than this, along the ground, are dropped.
    public static let minStep = 0.5
    /// A line shorter than this, along the ground, isn't a prediction yet.
    public static let minimumReach = 5.0
    /// When he lets go in mid-air the line carries on down to the ground,
    /// at his own average slope but never flatter than this (about 5°), so a
    /// line that stops climbing still comes down somewhere.
    public static let shallowestFinish = -0.08

    public private(set) var points: [PathPoint]

    public init(start: PathPoint) {
        points = [start]
    }

    public var start: PathPoint { points[0] }
    public var end: PathPoint { points[points.count - 1] }

    /// The line has reached the ground.
    public var hasLanded: Bool { points.count > 1 && end.y <= 0 }

    /// Adds where the finger is now, if it has moved forward.
    public mutating func extend(to p: PathPoint) {
        guard !hasLanded, p.x >= end.x + Self.minStep else { return }
        points.append(PathPoint(x: p.x, y: max(0, p.y)))
    }

    /// Finger lifted: bring the line down to the ground if it isn't already.
    public mutating func finish() {
        guard points.count > 1, end.y > 0 else { return }
        let run = end.x - start.x
        let average = run > 0 ? (end.y - start.y) / run : Self.shallowestFinish
        let slope = min(average, Self.shallowestFinish)
        points.append(PathPoint(x: end.x + end.y / -slope, y: 0))
    }

    /// Long enough to count as a prediction.
    public var isUsable: Bool { end.x - start.x >= Self.minimumReach }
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

/// How close the prediction came to the flight.
public struct PredictionResult: Sendable, Equatable {
    /// Average height difference between the two lines, over the whole
    /// distance either of them covers, as a fraction of the launch height.
    /// Where one has landed and the other hasn't, the one on the ground
    /// counts as height 0, so guessing the wrong distance costs as much as
    /// guessing the wrong height.
    public let gap: Double
    /// 0 to 3.
    public let stars: Int
    public let predicted: [PathPoint]
    public let flown: [PathPoint]

    /// Largest gap that still earns 3, 2 and 1 stars. Measured on the Python
    /// reference (hands-off, sweet-spot ballast, lands at 378 m): a straight
    /// line to the right spot scores 0.02, landing 15% long 0.06, 30% long
    /// 0.11, twice as far 0.25, half as far 0.26, a nose-dive into the foot
    /// of the cliff 0.49.
    public static let starThresholds = [0.07, 0.14, 0.25]

    public init(predicted: PredictedPath, flown: [PathPoint], launchHeight: Double) {
        self.predicted = predicted.points
        self.flown = PathMath.forwardEnvelope(flown)
        gap = Self.gap(predicted: predicted.points, flown: self.flown, launchHeight: launchHeight)
        stars = Self.stars(forGap: gap)
    }

    public static func gap(predicted: [PathPoint], flown: [PathPoint], launchHeight: Double,
                           samples: Int = 240) -> Double {
        let start = min(predicted.first?.x ?? 0, flown.first?.x ?? 0)
        let end = max(predicted.last?.x ?? 0, flown.last?.x ?? 0)
        guard end > start, launchHeight > 0 else { return 0 }
        var total = 0.0
        for i in 0 ..< samples {
            let x = start + (end - start) * (Double(i) + 0.5) / Double(samples)
            total += abs(PathMath.height(of: predicted, at: x) - PathMath.height(of: flown, at: x))
        }
        return total / Double(samples) / launchHeight
    }

    public static func stars(forGap gap: Double) -> Int {
        starThresholds.filter { gap <= $0 }.count
    }
}
