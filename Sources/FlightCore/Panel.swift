import Foundation

/// A single lifting surface or drag-producing body, described in body frame.
///
/// Body frame: +x points forward out of the nose, +y points up through the
/// canopy. Positions are measured from the airframe origin, NOT from the centre
/// of gravity -- the CG moves as the player slides weight around, and the parts
/// do not.
public struct Panel: Identifiable, Sendable {
    public enum Role: String, Codable, Sendable {
        case wing       // main lifting surface
        case tail       // horizontal stabiliser; accepts elevator deflection
        case canard     // forward stabiliser; accepts elevator deflection
        case body       // fuselage; little lift, mostly drag
    }

    public let id: String
    public let role: Role
    /// Position of the aerodynamic centre in body frame, metres.
    public let x: Double
    public let y: Double
    /// Streamwise chord, metres.
    public let chord: Double
    /// Span normal to the screen, metres. Sets area; the sim stays 2D.
    public let span: Double
    /// Mounting angle relative to the body x-axis, radians. Positive = nose-up.
    public let incidence: Double
    public let zeroLiftDrag: Double
    public let oswaldEfficiency: Double
    public let stallAngle: Double

    public var area: Double { chord * span }
    public var aspectRatio: Double { area > 0 ? (span * span) / area : 1.0 }

    /// Finite-wing lift slope per radian. Fuselages are heavily derated: a
    /// slab-sided body does generate lift, but nothing like a wing.
    public var liftSlope: Double {
        let base = 2 * .pi * aspectRatio / (aspectRatio + 2.0)
        return role == .body ? base * 0.15 : base
    }

    /// True if this surface responds to pitch control input.
    public var isControlSurface: Bool { role == .tail || role == .canard }

    public init(
        id: String,
        role: Role,
        x: Double,
        y: Double = 0,
        chord: Double,
        span: Double,
        incidenceDegrees: Double = 0,
        zeroLiftDrag: Double = 0.02,
        oswaldEfficiency: Double = 0.85,
        stallAngleDegrees: Double = 14
    ) {
        self.id = id
        self.role = role
        self.x = x
        self.y = y
        self.chord = chord
        self.span = span
        self.incidence = incidenceDegrees * .pi / 180
        self.zeroLiftDrag = zeroLiftDrag
        self.oswaldEfficiency = oswaldEfficiency
        self.stallAngle = stallAngleDegrees * .pi / 180
    }
}

/// Per-panel results, retained so the presentation layer can draw the
/// invisible quantities. This is the whole point of the game -- do not strip
/// these out as an optimisation.
public struct PanelDiagnostic: Sendable {
    public let panelID: String
    public let angleOfAttack: Double
    public let liftCoefficient: Double
    public let lift: Double
    public let drag: Double
    public let isStalled: Bool
    /// How far into stall, 0 at the break and 1 fully separated. Drives the
    /// wing's colour ramp in the UI.
    public let stallSeverity: Double
    /// Direction of the air arriving at this panel, body frame, radians from
    /// +x. Includes the `omega x r` rotation term, so it is the flow the panel
    /// actually sees: `incidence (+ elevator) - localFlowAngle` is exactly
    /// `angleOfAttack`. The replay draws the velocity arrow and the lift and
    /// drag arrows along it.
    public let localFlowAngle: Double
    /// Speed of that local flow, m/s.
    public let localSpeed: Double

    public init(panelID: String, angleOfAttack: Double, liftCoefficient: Double,
                lift: Double, drag: Double, isStalled: Bool, stallSeverity: Double,
                localFlowAngle: Double = 0, localSpeed: Double = 0) {
        self.panelID = panelID
        self.angleOfAttack = angleOfAttack
        self.liftCoefficient = liftCoefficient
        self.lift = lift
        self.drag = drag
        self.isStalled = isStalled
        self.stallSeverity = stallSeverity
        self.localFlowAngle = localFlowAngle
        self.localSpeed = localSpeed
    }
}
