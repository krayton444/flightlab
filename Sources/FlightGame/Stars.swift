import Foundation

/// Stars for a flight: three flags along the course, one star for each he
/// gets past. A well-balanced glider of the starting parts earns two; the
/// third takes a better build or a good hand on the stick.
public enum StarFlags {
    /// Distances of the flags, feet.
    public static let feet: [Double] = [600, 1000, 1400]
    public static var metres: [Double] { feet.map(Feet.toMetres) }

    public static func stars(forDistance metres: Double) -> Int {
        Self.metres.filter { metres >= $0 }.count
    }

    /// The next flag he hasn't reached, in metres, if any.
    public static func nextFlag(after metres: Double) -> Double? {
        Self.metres.first { $0 > metres }
    }
}
