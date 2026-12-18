import CoreGraphics
import Foundation

/// The rendering boundary. FlightCore works in SI metres; everything on
/// screen is in points. Convert here and nowhere else.
enum Units {
    /// 100 points per metre puts the 1 m glider at roughly a tenth of an iPad's
    /// width, big enough to see the tail move.
    static let pointsPerMetre: CGFloat = 100

    static func points(_ metres: Double) -> CGFloat {
        CGFloat(metres) * pointsPerMetre
    }

    static func point(x: Double, y: Double) -> CGPoint {
        CGPoint(x: points(x), y: points(y))
    }

    static func metres(_ points: CGFloat) -> Double {
        Double(points / pointsPerMetre)
    }
}

/// What he reads: distances and altitudes in feet. The model stays in
/// metres; this is the only place they turn into feet.
enum FeetText {
    /// "1,240 ft", rounded to `step` feet.
    static func feet(_ metres: Double, step: Double = 1) -> String {
        let feet = (Feet.fromMetres(metres) / step).rounded() * step
        return label(feet: Int(feet))
    }

    /// "1,200 ft", for a number that is already in whole feet.
    static func label(feet: Int) -> String {
        "\(feet.formatted()) ft"
    }
}
