import Foundation

/// Atmospheric and physical constants. Sea-level ISA; the game has no altitude
/// band wide enough to justify a density model.
public enum Physics {
    public static let airDensity: Double = 1.225   // kg/m^3
    public static let gravity: Double = 9.81       // m/s^2
}

/// Lift and drag coefficients for a thin lifting surface, valid for the full
/// +/-180 deg angle-of-attack range.
///
/// Attached flow uses a linear lift slope with induced drag from the
/// Oswald-efficiency polar. Past stall the model blends into a flat-plate
/// approximation over a 10 deg band, which keeps forces finite and physically
/// sensible when the airframe tumbles. Without that blend a departed aircraft
/// produces garbage forces and the simulation looks broken rather than wrong.
public struct AeroCoefficients {
    public let lift: Double
    public let drag: Double

    public init(lift: Double, drag: Double) {
        self.lift = lift
        self.drag = drag
    }
}

public func aeroCoefficients(
    angleOfAttack alpha: Double,
    aspectRatio: Double,
    zeroLiftDrag cd0: Double,
    liftSlope: Double,
    stallAngle: Double,
    oswaldEfficiency e: Double
) -> AeroCoefficients {
    // Wrap into [-pi, pi] so a tumbling airframe stays in the model's domain.
    var a = alpha.truncatingRemainder(dividingBy: 2 * .pi)
    if a > .pi { a -= 2 * .pi }
    if a < -.pi { a += 2 * .pi }

    let plateLift = 2.0 * sin(a) * cos(a)
    let plateDrag = 2.0 * sin(a) * sin(a)

    let magnitude = abs(a)
    let attachedLift = liftSlope * (magnitude <= stallAngle ? a : (a < 0 ? -stallAngle : stallAngle))
    let inducedDrag = (attachedLift * attachedLift) / (.pi * aspectRatio * e)
    let attachedDrag = cd0 + inducedDrag

    if magnitude <= stallAngle {
        return AeroCoefficients(lift: attachedLift, drag: attachedDrag)
    }

    // Smoothstep blend across the post-stall band.
    let band = 10.0 * .pi / 180.0
    let raw = min(1.0, (magnitude - stallAngle) / band)
    let t = raw * raw * (3 - 2 * raw)

    return AeroCoefficients(
        lift: (1 - t) * attachedLift + t * plateLift,
        drag: (1 - t) * attachedDrag + t * plateDrag
    )
}
