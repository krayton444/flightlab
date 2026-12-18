import CoreGraphics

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
