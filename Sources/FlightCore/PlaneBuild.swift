import Foundation

/// The parts a player picks in the hangar: one from each row. Each choice
/// is a real part with its own size, weight and place on the airframe, so
/// every swap changes how the aircraft flies through the same physics.
public struct PlaneBuild: Codable, Hashable, Sendable {
    public enum Wing: String, Codable, CaseIterable, Sendable {
        case small, medium, large
    }
    public enum Tail: String, Codable, CaseIterable, Sendable {
        case none, small, large
    }
    public enum Body: String, Codable, CaseIterable, Sendable {
        case short, long
    }
    public enum Nose: String, Codable, CaseIterable, Sendable {
        case plain, weight, propeller
    }

    public var wing: Wing
    public var tail: Tail
    public var body: Body
    public var nose: Nose

    public init(wing: Wing = .medium, tail: Tail = .small, body: Body = .long, nose: Nose = .plain) {
        self.wing = wing
        self.tail = tail
        self.body = body
        self.nose = nose
    }

    /// The validated reference glider.
    public static let reference = PlaneBuild()

    public var hasTail: Bool { tail != .none }
    public var hasPropeller: Bool { nose == .propeller }
}

extension PlaneBuild.Wing {
    public var kind: Catalog.PartKind {
        switch self {
        case .small: return .wingSmall
        case .medium: return .wingMedium
        case .large: return .wingLarge
        }
    }
}

extension PlaneBuild.Tail {
    public var kind: Catalog.PartKind? {
        switch self {
        case .none: return nil
        case .small: return .tailSmall
        case .large: return .tailLarge
        }
    }
}

extension PlaneBuild.Body {
    public var kind: Catalog.PartKind { self == .short ? .bodyShort : .bodyLong }

    /// Where the fuselage panel's centre sits.
    public var panelX: Double { self == .short ? -0.12 : -0.20 }
    /// Where the tail mounts, at the end of the boom.
    public var tailX: Double { self == .short ? -0.55 : -0.75 }
    /// The very front of the nose, where a weight or propeller goes.
    public var noseX: Double { self == .short ? 0.23 : 0.30 }
}

extension PlaneBuild.Nose {
    public var kind: Catalog.PartKind? {
        switch self {
        case .plain: return nil
        case .weight: return .noseWeight
        case .propeller: return .propeller
        }
    }
}

extension Catalog {
    /// A part and where it sits along the airframe.
    struct PlacedPart {
        let kind: PartKind
        let x: Double
    }

    static func placedParts(of build: PlaneBuild) -> [PlacedPart] {
        var parts = [PlacedPart(kind: build.wing.kind, x: 0),
                     PlacedPart(kind: build.body.kind, x: build.body.panelX)]
        if let tail = build.tail.kind {
            parts.append(PlacedPart(kind: tail, x: build.body.tailX))
        }
        if let nose = build.nose.kind {
            parts.append(PlacedPart(kind: nose, x: build.body.noseX))
        }
        return parts
    }

    /// The airframe a build makes, with the ballast slider at `ballast`.
    ///
    /// Built as a change from the reference glider: the reference's measured
    /// mass, centre of gravity and inertia (ballast included), minus the
    /// reference parts, plus this build's parts. So the reference build is
    /// exactly `referenceGlider(centreOfGravityX: ballast)`, and every other
    /// build carries the same ballast and fittings and differs only by its
    /// parts. Swap a heavy nose on and the centre of gravity moves forward;
    /// a bigger tail moves the neutral point aft. Nothing is scripted.
    public static func airframe(for build: PlaneBuild, ballast: Double) -> Airframe {
        let reference = referenceGlider(centreOfGravityX: ballast)
        func partMass(_ kind: PartKind) -> Double { Catalog.mass(of: kind) }
        let mine = placedParts(of: build)
        let theirs = placedParts(of: .reference)

        let totalMass = reference.mass
            + mine.reduce(0) { $0 + partMass($1.kind) }
            - theirs.reduce(0) { $0 + partMass($1.kind) }
        let moment = reference.mass * ballast
            + mine.reduce(0) { $0 + partMass($1.kind) * $1.x }
            - theirs.reduce(0) { $0 + partMass($1.kind) * $1.x }
        let cg = moment / totalMass
        // Parallel-axis: each part's mass at its distance from the new CG.
        func spin(_ parts: [PlacedPart]) -> Double {
            parts.reduce(0) { $0 + partMass($1.kind) * ($1.x - cg) * ($1.x - cg) }
        }
        let inertia = reference.pitchInertia + spin(mine) - spin(theirs)

        let panels = mine.compactMap { panel(for: $0.kind, at: $0.x) }
        let thrust = mine.reduce(0) { $0 + Self.thrust(of: $1.kind) }
        return Airframe(panels: panels, mass: totalMass, pitchInertia: inertia,
                        centreOfGravityX: cg, thrust: thrust)
    }
}

/// When a flight that reaches the ground counts as a landing rather than a
/// crash. Shared by the game and the hangar's "will it fly?" check.
public enum Touchdown {
    public static let maxSinkRate = 2.5        // m/s
    public static let maxPitch = 20.0 * .pi / 180
    public static let maxSpeed = 16.0          // m/s

    public static func isGentle(sinkRate: Double, pitch: Double, speed: Double) -> Bool {
        sinkRate < maxSinkRate && abs(pitch) < maxPitch && speed < maxSpeed
    }
}

extension Airframe {
    /// The slowest the main wing can fly level before it stalls, m/s.
    public var stallSpeed: Double {
        guard let wing = panels.first(where: { $0.role == .wing }) else { return .infinity }
        let maxLift = wing.liftSlope * wing.stallAngle
        return (2 * wingLoading / (Physics.airDensity * maxLift)).squareRoot()
    }
}
