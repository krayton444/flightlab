import Foundation

/// The single control: a vertical drag. Drag up for nose up.
///
/// The reference glider is very sensitive in pitch: holding 2 degrees of up
/// elevator is enough to stall it at the best-glide balance point. Full stick
/// is therefore only a few degrees, with an expo curve so small drags make
/// small corrections and a big drag still stalls it on purpose.
enum PitchControl {
    /// Elevator deflection at full stick, degrees.
    static let maxDeflectionDegrees = 4.0
    /// Vertical drag, in points, that reaches full stick.
    static let fullDragPoints = 120.0
    /// First-order servo lag, seconds. Keeps a jabbed finger from kicking the
    /// tail instantaneously.
    static let servoTimeConstant = 0.08

    /// Stick in -1...1, positive is pull (nose up). Returns elevator in
    /// radians in the model's convention, where positive tail incidence pushes
    /// the nose down, so pulling gives a negative deflection.
    static func elevator(forStick stick: Double) -> Double {
        let s = min(1, max(-1, stick))
        let degrees = maxDeflectionDegrees * (0.4 * s + 0.6 * s * s * s)
        return -degrees * .pi / 180
    }

    static func stick(forDrag points: Double) -> Double {
        min(1, max(-1, points / fullDragPoints))
    }
}

/// Scripted stick input, used only by the demo mode that CI records. It feeds
/// the same path a finger does.
struct Autopilot {
    struct Segment {
        let start: Double
        let end: Double
        let stick: Double
    }

    let segments: [Segment]

    init(_ segments: [(Double, Double, Double)]) {
        self.segments = segments.map { Segment(start: $0.0, end: $0.1, stick: $0.2) }
    }

    func stick(at time: Double) -> Double {
        segments.first { time >= $0.start && time < $0.end }?.stick ?? 0
    }
}
