import Foundation

/// Rigid-body state in the world frame.
/// World frame: +X to the right, +Y up. Pitch is measured nose-up from +X.
public struct FlightState: Sendable {
    public var x: Double
    public var y: Double
    public var velocityX: Double
    public var velocityY: Double
    public var pitch: Double        // radians
    public var pitchRate: Double    // rad/s

    public init(x: Double = 0, y: Double = 0,
                velocityX: Double = 0, velocityY: Double = 0,
                pitch: Double = 0, pitchRate: Double = 0) {
        self.x = x
        self.y = y
        self.velocityX = velocityX
        self.velocityY = velocityY
        self.pitch = pitch
        self.pitchRate = pitchRate
    }

    public var speed: Double { (velocityX * velocityX + velocityY * velocityY).squareRoot() }

    /// Flight path angle: the direction the aircraft is actually travelling,
    /// as opposed to where its nose points. The difference between this and
    /// `pitch` is the fuselage angle of attack, and showing both lines on
    /// screen is the single most effective teaching device in the game.
    public var flightPathAngle: Double { atan2(velocityY, velocityX) }

    /// Launch helper: speed and direction rather than components.
    public static func launched(
        from x: Double, _ y: Double, speed: Double, angle: Double
    ) -> FlightState {
        FlightState(x: x, y: y,
                    velocityX: speed * cos(angle), velocityY: speed * sin(angle),
                    pitch: angle, pitchRate: 0)
    }
}

/// One frame of simulation output, including everything the view needs.
public struct SimulationFrame: Sendable {
    public let state: FlightState
    public let diagnostics: [PanelDiagnostic]
    public let loadFactor: Double     // g
    public let angleOfAttack: Double  // fuselage reference, radians
}

public struct Simulator: Sendable {
    public var airframe: Airframe
    /// Extra pitch-rate damping, N m per rad/s. Zero is physically honest and
    /// leaves a long, lightly damped phugoid -- visible porpoising that is
    /// genuinely instructive. Raise it if playtesting says the oscillation
    /// outlasts a ten-year-old's patience. See Docs/PHYSICS.md.
    public var pitchDamping: Double
    /// Steady wind along the ground, m/s: positive blows the way he flies
    /// (a tailwind), negative into his face (a headwind). The air itself
    /// moves, so every surface feels the flow relative to the air, not the
    /// ground; a plane that is slow through the air is pushed around more,
    /// for longer. Zero, the default, is still air.
    public var windX: Double

    public init(airframe: Airframe, pitchDamping: Double = 0, windX: Double = 0) {
        self.airframe = airframe
        self.pitchDamping = pitchDamping
        self.windX = windX
    }

    private struct Derivative {
        var dx = 0.0, dy = 0.0, dvx = 0.0, dvy = 0.0, dPitch = 0.0, dPitchRate = 0.0
    }

    private func derivative(_ s: FlightState, elevator: Double) -> (Derivative, AeroLoads) {
        let c = cos(s.pitch), sn = sin(s.pitch)

        // Rotate the velocity through the air (ground velocity less the
        // wind) into body frame.
        let airVx = s.velocityX - windX
        let bodyVx =  airVx * c + s.velocityY * sn
        let bodyVy = -airVx * sn + s.velocityY * c

        let loads = airframe.loads(
            velocityX: bodyVx, velocityY: bodyVy,
            pitchRate: s.pitchRate, elevator: elevator)

        // Rotate body forces back out to world, then add weight.
        let worldFx = loads.forceX * c - loads.forceY * sn
        let worldFy = loads.forceX * sn + loads.forceY * c - airframe.mass * Physics.gravity

        var d = Derivative()
        d.dx = s.velocityX
        d.dy = s.velocityY
        d.dvx = worldFx / airframe.mass
        d.dvy = worldFy / airframe.mass
        d.dPitch = s.pitchRate
        d.dPitchRate = (loads.pitchMoment - pitchDamping * s.pitchRate) / airframe.pitchInertia
        return (d, loads)
    }

    private func advance(_ s: FlightState, _ d: Derivative, _ h: Double) -> FlightState {
        FlightState(
            x: s.x + d.dx * h, y: s.y + d.dy * h,
            velocityX: s.velocityX + d.dvx * h,
            velocityY: s.velocityY + d.dvy * h,
            pitch: s.pitch + d.dPitch * h,
            pitchRate: s.pitchRate + d.dPitchRate * h)
    }

    /// Classical RK4. Validated stable to dt = 1/30 s even through a full
    /// tumble, so the sim can run on the display frame clock without
    /// substepping. Do not swap this for forward Euler.
    public func step(_ s: FlightState, dt: Double, elevator: Double = 0) -> SimulationFrame {
        let (k1, loads) = derivative(s, elevator: elevator)
        let (k2, _) = derivative(advance(s, k1, dt / 2), elevator: elevator)
        let (k3, _) = derivative(advance(s, k2, dt / 2), elevator: elevator)
        let (k4, _) = derivative(advance(s, k3, dt), elevator: elevator)

        var d = Derivative()
        d.dx = (k1.dx + 2 * k2.dx + 2 * k3.dx + k4.dx) / 6
        d.dy = (k1.dy + 2 * k2.dy + 2 * k3.dy + k4.dy) / 6
        d.dvx = (k1.dvx + 2 * k2.dvx + 2 * k3.dvx + k4.dvx) / 6
        d.dvy = (k1.dvy + 2 * k2.dvy + 2 * k3.dvy + k4.dvy) / 6
        d.dPitch = (k1.dPitch + 2 * k2.dPitch + 2 * k3.dPitch + k4.dPitch) / 6
        d.dPitchRate = (k1.dPitchRate + 2 * k2.dPitchRate + 2 * k3.dPitchRate + k4.dPitchRate) / 6

        let next = advance(s, d, dt)
        // Angle of attack is against the air the plane moves through.
        let aoa = next.pitch - atan2(next.velocityY, next.velocityX - windX)
        let normalAccel = (d.dvx * -sin(next.pitch) + d.dvy * cos(next.pitch))
        let g = normalAccel / Physics.gravity + cos(next.pitch)

        return SimulationFrame(state: next, diagnostics: loads.diagnostics,
                               loadFactor: g, angleOfAttack: aoa)
    }

    /// Run a whole flight without rendering. Used for the prediction ghost, for
    /// the pre-launch "will it fly?" check in the hangar, and for the tests.
    public func fly(
        from start: FlightState,
        duration: Double,
        dt: Double = 1.0 / 120.0,
        groundLevel: Double = 0,
        elevator: @Sendable (Double) -> Double = { _ in 0 }
    ) -> [SimulationFrame] {
        var frames: [SimulationFrame] = []
        var s = start
        var t = 0.0
        frames.reserveCapacity(Int(duration / dt) + 1)
        while t < duration && s.y > groundLevel {
            let frame = step(s, dt: dt, elevator: elevator(t))
            s = frame.state
            frames.append(frame)
            t += dt
        }
        return frames
    }
}
