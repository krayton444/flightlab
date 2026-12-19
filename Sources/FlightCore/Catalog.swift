import Foundation

/// The validated reference airframe and the starting part palette.
///
/// Every number here was tuned by sweeping the model numerically; see
/// Docs/PHYSICS.md for the measured behaviour. Changing them changes how the
/// game teaches, so change them deliberately and re-run FlightCoreTests.
public enum Catalog {

    // MARK: - Reference glider

    /// Centre-of-gravity positions, forward to aft, that the ballast slider maps
    /// onto. Measured behaviour across this range:
    ///
    ///   x = -0.020  SM +27%  14.4 m/s  -6.4 deg   nose-heavy, fast, steep
    ///   x = -0.040  SM +19%  12.0 m/s  -5.3 deg
    ///   x = -0.055  SM +13%   9.8 m/s  -4.7 deg   best glide, L/D 12.3
    ///   x = -0.060  SM +11%   8.6 m/s  -1.6 deg   floaty, heavy porpoising
    ///   x = -0.070  SM  +7%   departs             tumbles
    ///
    /// The cliff between -0.060 and -0.070 is intentional and is the lesson.
    ///
    /// The slider value is where the ballast would put the reference glider's
    /// centre of gravity; other builds weigh more or less in other places, so
    /// the same slider position gives them a different one (see
    /// `airframe(for:ballast:)`). The range runs far aft so the nose-heavy
    /// builds (propeller, nose weight, short body) get as much aft travel as
    /// it can give them, though some of them still have no steady setting
    /// (see Docs/PHYSICS.md); the reference glider tumbles over that end.
    public static let ballastRange: ClosedRange<Double> = -0.130 ... -0.015
    public static let ballastSweetSpot: Double = -0.055
    /// Aft of this the aircraft departs. The UI shades it, but does not block it.
    public static let ballastDepartureThreshold: Double = -0.065

    public static func referenceGlider(
        centreOfGravityX: Double = ballastSweetSpot
    ) -> Airframe {
        Airframe(
            panels: [
                Panel(id: "wing", role: .wing, x: 0.0, chord: 0.24, span: 1.50,
                      incidenceDegrees: 2.0, zeroLiftDrag: 0.018),
                Panel(id: "body", role: .body, x: -0.20, chord: 1.00, span: 0.06,
                      incidenceDegrees: 0.0, zeroLiftDrag: 0.060),
                Panel(id: "tail", role: .tail, x: -0.75, chord: 0.12, span: 0.45,
                      incidenceDegrees: -1.0, zeroLiftDrag: 0.020)
            ],
            mass: 1.5,
            pitchInertia: 0.18,
            centreOfGravityX: centreOfGravityX,
            meanChord: 0.24
        )
    }

    /// The reference airframe with the tail removed. Level 3's whole lesson:
    /// one tap, immediate tumble, completely legible.
    public static func taillessGlider() -> Airframe {
        var a = referenceGlider()
        a.panels.removeAll { $0.role == .tail }
        return a
    }

    // MARK: - Part palette

    /// Deliberately small. Ten parts is already a large search space for a
    /// ten-year-old; a hundred is paralysis. Add parts only when a level needs
    /// one, and retire any part that never changes a decision.
    public enum PartKind: String, Codable, CaseIterable, Sendable {
        case wingSmall, wingMedium, wingLarge
        case tailSmall, tailLarge
        case bodyShort, bodyLong
        case noseWeight
        case propeller
    }

    public static func panel(for kind: PartKind, at x: Double) -> Panel? {
        switch kind {
        case .wingSmall:
            return Panel(id: "wing", role: .wing, x: x, chord: 0.18, span: 1.10,
                         incidenceDegrees: 2.0, zeroLiftDrag: 0.018)
        case .wingMedium:
            return Panel(id: "wing", role: .wing, x: x, chord: 0.24, span: 1.50,
                         incidenceDegrees: 2.0, zeroLiftDrag: 0.018)
        case .wingLarge:
            return Panel(id: "wing", role: .wing, x: x, chord: 0.30, span: 1.95,
                         incidenceDegrees: 2.0, zeroLiftDrag: 0.020)
        case .tailSmall:
            // The reference glider's own tail.
            return Panel(id: "tail", role: .tail, x: x, chord: 0.12, span: 0.45,
                         incidenceDegrees: -1.0, zeroLiftDrag: 0.020)
        case .tailLarge:
            return Panel(id: "tail", role: .tail, x: x, chord: 0.14, span: 0.56,
                         incidenceDegrees: -1.0, zeroLiftDrag: 0.022)
        case .bodyShort:
            return Panel(id: "body", role: .body, x: x, chord: 0.70, span: 0.06,
                         zeroLiftDrag: 0.055)
        case .bodyLong:
            return Panel(id: "body", role: .body, x: x, chord: 1.00, span: 0.06,
                         zeroLiftDrag: 0.060)
        case .noseWeight, .propeller:
            return nil   // mass and thrust only, no aerodynamic surface
        }
    }

    public static func mass(of kind: PartKind) -> Double {
        switch kind {
        case .wingSmall: return 0.28
        case .wingMedium: return 0.40
        case .wingLarge: return 0.55
        case .tailSmall: return 0.07
        case .tailLarge: return 0.11
        case .bodyShort: return 0.45
        case .bodyLong: return 0.62
        case .noseWeight: return 0.25
        case .propeller: return 0.35
        }
    }

    /// Static thrust, newtons. One powered option keeps the trade-off legible:
    /// thrust buys climb but costs nose weight and shifts the CG forward.
    public static func thrust(of kind: PartKind) -> Double {
        kind == .propeller ? 5.5 : 0
    }

    /// How long the propeller runs after launch, seconds. A short burst: it
    /// buys height, then the aircraft has to glide like any other.
    public static let motorSeconds = 5.0

    // MARK: - Launch

    /// Every flight starts from the same cliff-top throw.
    public static let launchAltitude = 30.0
    public static let launchSpeed = 11.0
}
