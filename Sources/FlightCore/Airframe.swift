import Foundation

/// A complete player-built aircraft: geometry, mass properties, and power.
public struct Airframe: Sendable {
    public var panels: [Panel]
    public var mass: Double              // kg
    public var pitchInertia: Double      // kg m^2
    /// Centre of gravity in body frame. The player moves this by sliding ballast.
    public var centreOfGravityX: Double
    public var centreOfGravityY: Double
    /// Static thrust along body +x, newtons. Zero for a glider.
    public var thrust: Double
    /// Mean aerodynamic chord used to normalise static margin. Defaults to the
    /// largest wing's chord, which is right for every airframe this game allows.
    public var meanChord: Double

    public init(
        panels: [Panel],
        mass: Double,
        pitchInertia: Double,
        centreOfGravityX: Double,
        centreOfGravityY: Double = 0,
        thrust: Double = 0,
        meanChord: Double? = nil
    ) {
        self.panels = panels
        self.mass = mass
        self.pitchInertia = pitchInertia
        self.centreOfGravityX = centreOfGravityX
        self.centreOfGravityY = centreOfGravityY
        self.thrust = thrust
        self.meanChord = meanChord
            ?? panels.filter { $0.role == .wing }.map(\.chord).max()
            ?? 0.24
    }

    /// Where the aircraft's lift effectively acts as angle of attack changes.
    /// Ahead of this point the aircraft is stable; behind it, divergent.
    public var neutralPointX: Double {
        var weighted = 0.0
        var total = 0.0
        for panel in panels {
            let w = panel.liftSlope * panel.area
            weighted += w * panel.x
            total += w
        }
        return total > 0 ? weighted / total : 0
    }

    /// Distance from CG to neutral point as a fraction of mean chord.
    /// Positive is stable. This is the number the stability meter displays --
    /// as a bar, never as a figure, for a ten-year-old.
    public var staticMargin: Double {
        guard meanChord > 0 else { return 0 }
        return (centreOfGravityX - neutralPointX) / meanChord
    }

    public var wingArea: Double {
        panels.filter { $0.role == .wing }.reduce(0) { $0 + $1.area }
    }

    public var wingLoading: Double {
        wingArea > 0 ? mass * Physics.gravity / wingArea : .infinity
    }
}

/// Forces and moment about the CG, expressed in body frame.
public struct AeroLoads: Sendable {
    public let forceX: Double
    public let forceY: Double
    public let pitchMoment: Double
    public let diagnostics: [PanelDiagnostic]
}

extension Airframe {
    /// Sum the loads from every panel.
    ///
    /// - Parameters:
    ///   - velocityX/Y: CG velocity in BODY frame, m/s.
    ///   - pitchRate: body pitch rate, rad/s, positive nose-up.
    ///   - elevator: control deflection in radians, added to the incidence of
    ///     every control surface.
    public func loads(
        velocityX: Double,
        velocityY: Double,
        pitchRate: Double,
        elevator: Double = 0
    ) -> AeroLoads {
        var fx = thrust
        var fy = 0.0
        var moment = 0.0
        var diagnostics: [PanelDiagnostic] = []
        diagnostics.reserveCapacity(panels.count)

        for panel in panels {
            let rx = panel.x - centreOfGravityX
            let ry = panel.y - centreOfGravityY

            // Local flow includes the velocity contributed by body rotation:
            // v_local = v + omega x r. In 2D that reduces to the terms below,
            // and it is what produces natural pitch damping -- a tail far aft
            // sees a large velocity change when the aircraft rotates. Drop
            // these terms and the aircraft will oscillate forever.
            let ux = velocityX - pitchRate * ry
            let uy = velocityY + pitchRate * rx

            let speedSquared = ux * ux + uy * uy
            guard speedSquared > 1e-6 else {
                diagnostics.append(PanelDiagnostic(
                    panelID: panel.id, angleOfAttack: 0, liftCoefficient: 0,
                    lift: 0, drag: 0, isStalled: false, stallSeverity: 0))
                continue
            }
            let speed = speedSquared.squareRoot()

            var incidence = panel.incidence
            if panel.isControlSurface { incidence += elevator }

            let flowAngle = atan2(uy, ux)
            let alpha = incidence - flowAngle

            let c = aeroCoefficients(
                angleOfAttack: alpha,
                aspectRatio: panel.aspectRatio,
                zeroLiftDrag: panel.zeroLiftDrag,
                liftSlope: panel.liftSlope,
                stallAngle: panel.stallAngle,
                oswaldEfficiency: panel.oswaldEfficiency
            )

            let dynamicPressure = 0.5 * Physics.airDensity * speedSquared
            let lift = dynamicPressure * panel.area * c.lift
            let drag = dynamicPressure * panel.area * c.drag

            // Lift acts normal to the local flow, drag opposes it.
            let cosF = ux / speed
            let sinF = uy / speed
            let panelFx = -drag * cosF - lift * sinF
            let panelFy = -drag * sinF + lift * cosF

            fx += panelFx
            fy += panelFy
            moment += rx * panelFy - ry * panelFx

            let over = abs(alpha) - panel.stallAngle
            let severity = over <= 0 ? 0 : min(1.0, over / (10.0 * .pi / 180.0))
            diagnostics.append(PanelDiagnostic(
                panelID: panel.id,
                angleOfAttack: alpha,
                liftCoefficient: c.lift,
                lift: lift,
                drag: drag,
                isStalled: over > 0,
                stallSeverity: severity,
                localFlowAngle: flowAngle,
                localSpeed: speed
            ))
        }

        return AeroLoads(forceX: fx, forceY: fy, pitchMoment: moment,
                         diagnostics: diagnostics)
    }
}
