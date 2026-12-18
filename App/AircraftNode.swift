import SpriteKit
import FlightCore

/// Side-view drawing of an airframe, built from its panels so the picture and
/// the physics can never disagree about where the surfaces are. The node's
/// origin is the centre of gravity; its zRotation is the pitch angle.
@MainActor
final class AircraftNode: SKNode {
    static let wingColour = SKColor(red: 1.00, green: 0.84, blue: 0.22, alpha: 1)
    static let outline = SKColor(white: 0.18, alpha: 1)

    private let airframe: Airframe
    /// Rotating part of each control surface, keyed by panel id.
    private var controlSurfaces: [String: (node: SKNode, incidence: Double)] = [:]
    /// Lifting-surface shapes, keyed by panel id, for colouring.
    private(set) var surfaceShapes: [String: SKShapeNode] = [:]
    /// The drawing grouped into the parts it breaks into on a hard crash.
    private var fuselageParts: [SKNode] = []
    private var fuselageSpan: (front: Double, back: Double) = (0, 0)
    private var wingShape: (node: SKNode, panel: Panel)?
    private var tailGroup: (node: SKNode, panel: Panel)?

    init(airframe: Airframe) {
        self.airframe = airframe
        super.init()
        build()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Body-frame point (metres, from the airframe origin) to node points.
    func local(_ x: Double, _ y: Double) -> CGPoint {
        Units.point(x: x - airframe.centreOfGravityX, y: y - airframe.centreOfGravityY)
    }

    private func build() {
        // The ballast: a lead block in the fuselage, drawn where it would
        // have to be to put the centre of gravity where it is.
        let leadX = Ballast.weightX(forCentreOfGravity: airframe.centreOfGravityX)
        let lead = SKShapeNode(rectOf: CGSize(width: Units.points(0.07), height: Units.points(0.035)),
                               cornerRadius: Units.points(0.006))
        lead.fillColor = SKColor(white: 0.32, alpha: 1)
        lead.strokeColor = Self.outline
        lead.lineWidth = 1
        lead.position = local(leadX, 0.0)
        lead.zPosition = 4
        addChild(lead)
        fuselageParts.append(lead)

        let tail = airframe.panels.first { $0.isControlSurface }
        for panel in airframe.panels {
            switch panel.role {
            case .body:
                addFuselage(panel, boomEnd: tail.map { $0.x - 0.75 * $0.chord })
            case .wing:
                let shape = airfoil(panel, thickness: 0.13, camber: 0.03, fill: Self.wingColour)
                shape.zPosition = 3
                addChild(shape)
                surfaceShapes[panel.id] = shape
                wingShape = (node: shape as SKNode, panel: panel)
            case .tail, .canard:
                let group = SKNode()
                group.position = local(panel.x, panel.y)
                group.zPosition = 2
                addChild(group)
                if panel.role == .tail { group.addChild(fin(chord: panel.chord)) }
                let stabiliser = airfoil(panel, thickness: 0.10, camber: 0, fill: Self.wingColour, atOrigin: true)
                stabiliser.zPosition = 1
                group.addChild(stabiliser)
                controlSurfaces[panel.id] = (node: stabiliser as SKNode, incidence: panel.incidence)
                surfaceShapes[panel.id] = stabiliser
                if panel.role == .tail { tailGroup = (node: group, panel: panel) }
            }
        }
    }

    /// Thin aerofoil section, aerodynamic centre at quarter chord.
    private func airfoil(_ panel: Panel, thickness: Double, camber: Double,
                         fill: SKColor, atOrigin: Bool = false) -> SKShapeNode {
        let c = panel.chord
        let samples = 18
        var upper: [CGPoint] = []
        var lower: [CGPoint] = []
        for i in 0...samples {
            // Cosine spacing bunches points at the rounded leading edge.
            let xi = 0.5 * (1 - cos(Double(i) / Double(samples) * .pi))
            let yt = 5 * thickness * c * (0.2969 * xi.squareRoot() - 0.1260 * xi
                - 0.3516 * xi * xi + 0.2843 * xi * xi * xi - 0.1036 * xi * xi * xi * xi)
            let yc = camber * c * 4 * xi * (1 - xi)
            let x = c / 4 - xi * c
            upper.append(Units.point(x: x, y: yc + yt))
            lower.append(Units.point(x: x, y: yc - yt))
        }
        let path = CGMutablePath()
        path.addLines(between: upper + lower.reversed())
        path.closeSubpath()
        let shape = SKShapeNode(path: path)
        shape.fillColor = fill
        shape.strokeColor = Self.outline
        shape.lineWidth = 1
        shape.isAntialiased = true
        shape.zRotation = CGFloat(panel.incidence)
        if !atOrigin { shape.position = local(panel.x, panel.y) }
        return shape
    }

    private func addFuselage(_ panel: Panel, boomEnd: Double?) {
        let front = panel.x + panel.chord * 0.5
        let back = min(boomEnd ?? (panel.x - panel.chord * 0.5), panel.x - panel.chord * 0.5)
        let path = CGMutablePath()
        path.move(to: local(front, -0.004))
        path.addQuadCurve(to: local(front - 0.12, 0.048), control: local(front - 0.005, 0.044))
        path.addLine(to: local(front - 0.42, 0.040))
        path.addLine(to: local(front - 0.62, 0.016))
        path.addLine(to: local(back, 0.013))
        path.addLine(to: local(back, -0.010))
        path.addLine(to: local(front - 0.62, -0.013))
        path.addLine(to: local(front - 0.42, -0.034))
        path.addLine(to: local(front - 0.12, -0.042))
        path.addQuadCurve(to: local(front, -0.004), control: local(front - 0.01, -0.040))
        path.closeSubpath()
        let body = SKShapeNode(path: path)
        body.fillColor = SKColor(red: 0.20, green: 0.45, blue: 0.85, alpha: 1)
        body.strokeColor = Self.outline
        body.lineWidth = 1
        body.zPosition = 1
        addChild(body)
        fuselageParts.append(body)
        fuselageSpan = (front: front, back: back)

        let canopy = SKShapeNode(ellipseOf: CGSize(width: Units.points(0.15), height: Units.points(0.045)))
        canopy.position = local(front - 0.15, 0.040)
        canopy.fillColor = SKColor(red: 0.10, green: 0.16, blue: 0.28, alpha: 1)
        canopy.strokeColor = Self.outline
        canopy.lineWidth = 1
        canopy.zPosition = 0.5
        addChild(canopy)
        fuselageParts.append(canopy)
    }

    private func fin(chord: Double) -> SKShapeNode {
        let path = CGMutablePath()
        let p = { (x: Double, y: Double) in Units.point(x: x, y: y) }
        path.move(to: p(0.02, 0.010))
        path.addLine(to: p(-0.07, 0.16))
        path.addLine(to: p(-0.125, 0.16))
        path.addLine(to: p(-0.125, 0.010))
        path.closeSubpath()
        let fin = SKShapeNode(path: path)
        fin.fillColor = SKColor(red: 0.20, green: 0.45, blue: 0.85, alpha: 1)
        fin.strokeColor = Self.outline
        fin.lineWidth = 1
        fin.zPosition = 0
        return fin
    }

    /// The whole tail moves with the elevator, exactly as the model has it.
    /// Each lifting surface reddens as it goes past its stall break.
    func update(elevator: Double, diagnostics: [PanelDiagnostic]?) {
        for (_, surface) in controlSurfaces {
            surface.node.zRotation = CGFloat(surface.incidence + elevator)
        }
        for (id, shape) in surfaceShapes {
            let severity = diagnostics?.first { $0.panelID == id }?.stallSeverity ?? 0
            shape.fillColor = Self.wingColour.mixed(with: ReplayOverlayNode.stallRed, amount: severity)
        }
    }

    // MARK: - Crash

    func runCrashPuff() {
        guard let parent else { return }
        for i in 0..<7 {
            let puff = SKShapeNode(circleOfRadius: Units.points(0.08))
            puff.name = "crashPuff"
            puff.fillColor = SKColor(red: 0.55, green: 0.45, blue: 0.32, alpha: 0.85)
            puff.strokeColor = .clear
            puff.position = CGPoint(x: position.x + CGFloat(i - 3) * 9, y: position.y + 4)
            puff.zPosition = 11
            parent.addChild(puff)
            let drift = CGVector(dx: CGFloat(i - 3) * 14, dy: 30 + CGFloat(i % 3) * 12)
            puff.run(.sequence([
                .group([.move(by: drift, duration: 0.9), .scale(to: 3.2, duration: 0.9), .fadeOut(withDuration: 0.9)]),
                .removeFromParent()
            ]))
        }
    }

    func clearCrash() {
        parent?.children.filter { $0.name == "crashPuff" }.forEach { $0.removeFromParent() }
    }

    /// Copies of the drawing, cut into the pieces a hard crash throws: body,
    /// wing, tail, and three splinters. Copies keep their current colour and
    /// elevator angle, so the pieces look exactly like the glider did.
    func breakupParts() -> [DebrisNode.Part] {
        let cgX = airframe.centreOfGravityX
        let cgY = airframe.centreOfGravityY
        var parts: [DebrisNode.Part] = []

        func piece(_ nodes: [SKNode], centreX: Double, centreY: Double) -> SKNode {
            let container = SKNode()
            let offset = local(centreX, centreY)
            for node in nodes {
                guard let copy = node.copy() as? SKNode else { continue }
                copy.position = CGPoint(x: node.position.x - offset.x, y: node.position.y - offset.y)
                container.addChild(copy)
            }
            return container
        }

        // Body first: the camera follows it.
        if !fuselageParts.isEmpty {
            let cx = 0.5 * (fuselageSpan.front + fuselageSpan.back)
            let half = 0.5 * (fuselageSpan.front - fuselageSpan.back)
            parts.append(.init(node: piece(fuselageParts, centreX: cx, centreY: 0.005),
                               centreX: cx - cgX, centreY: 0.005 - cgY,
                               halfLength: half, halfHeight: 0.045,
                               kickX: 0, kickY: 0.10, spin: -4))
        }
        if let wing = wingShape {
            let p = wing.panel
            let cx = p.x - 0.25 * p.chord
            parts.append(.init(node: piece([wing.node], centreX: cx, centreY: p.y),
                               centreX: cx - cgX, centreY: p.y - cgY,
                               halfLength: 0.5 * p.chord, halfHeight: 0.02,
                               kickX: -0.12, kickY: 0.30, spin: 8))
        }
        if let tail = tailGroup {
            let p = tail.panel
            // Stabiliser and fin together reach from just ahead of the
            // stabiliser's quarter chord back to the fin's trailing edge.
            let cx = p.x - 0.05
            let cy = p.y + 0.075
            parts.append(.init(node: piece([tail.node], centreX: cx, centreY: cy),
                               centreX: cx - cgX, centreY: cy - cgY,
                               halfLength: 0.08, halfHeight: 0.085,
                               kickX: -0.15, kickY: 0.38, spin: -12))
        }

        // Splinters off the wing and the nose.
        let blue = SKColor(red: 0.20, green: 0.45, blue: 0.85, alpha: 1)
        let splinters: [(colour: SKColor, x: Double, kickX: Double, kickY: Double, spin: Double)] = [
            (Self.wingColour, 0.00, -0.25, 0.35, 15),
            (Self.wingColour, -0.10, 0.15, 0.40, -15),
            (blue, 0.25, 0.05, 0.45, 10)
        ]
        for (colour, x, kickX, kickY, spin) in splinters {
            let shard = SKShapeNode(rectOf: CGSize(width: Units.points(0.07), height: Units.points(0.018)),
                                    cornerRadius: 1)
            shard.fillColor = colour
            shard.strokeColor = Self.outline
            shard.lineWidth = 1
            let container = SKNode()
            container.addChild(shard)
            parts.append(.init(node: container, centreX: x - cgX, centreY: -cgY,
                               halfLength: 0.035, halfHeight: 0.009,
                               kickX: kickX, kickY: kickY, spin: spin))
        }
        return parts
    }
}

extension SKColor {
    /// Linear blend towards `other`; `amount` 0 is self, 1 is other.
    func mixed(with other: SKColor, amount: Double) -> SKColor {
        let t = CGFloat(min(1, max(0, amount)))
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        other.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return SKColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t,
                       blue: b1 + (b2 - b1) * t, alpha: a1 + (a2 - a1) * t)
    }
}
