import Foundation

/// The ballast slider (M4): where the lead weight sits for a given centre of
/// gravity, and how the stability meter reads.
///
/// The slider sets the centre of gravity directly, over
/// `Catalog.ballastRange`. The weight is only drawn, but it is drawn where
/// it would really have to be: a 250 g lead block (the palette's nose
/// weight) in a 1.5 kg glider whose CG without it sits at -0.045 m, so
/// sliding the CG 6 cm moves the block 36 cm along the fuselage.
public enum Ballast {
    public static let weightMass = 0.25        // kg
    public static let totalMass = 1.5          // kg
    public static let emptyCentreOfGravityX = -0.045   // m, glider without the block

    /// Body-frame x of the lead block for this centre of gravity.
    public static func weightX(forCentreOfGravity cg: Double) -> Double {
        (totalMass * cg - (totalMass - weightMass) * emptyCentreOfGravityX) / weightMass
    }

    public enum Stability: Equatable, Sendable {
        /// Aft of the departure point: it will stall and tumble.
        case tumbles
        /// Between departure and the floaty end of the good range: porpoises.
        case twitchy
        case steady
    }

    /// How the stability meter reads for a centre of gravity, given where
    /// the airframe departs and where it starts to porpoise.
    public static func stability(centreOfGravity cg: Double, departsAft departure: Double,
                                 porpoisesAft porpoise: Double) -> Stability {
        if cg < departure { return .tumbles }
        if cg < porpoise { return .twitchy }
        return .steady
    }

    /// Fill of the stability meter, 0 to 1: static margin over the margin
    /// with the ballast all the way forward.
    public static func meterFraction(staticMargin: Double, fullForwardMargin: Double) -> Double {
        guard fullForwardMargin > 0 else { return 0 }
        return min(1, max(0, staticMargin / fullForwardMargin))
    }
}
