import SpriteKit
import FlightCore

/// Side-view drawing of an airframe, built from its panels so the picture and
/// the physics can never disagree about where the surfaces are. The node's
/// origin is the centre of gravity; its zRotation is the pitch angle.
@MainActor
final class AircraftNode: SKNode {
    static let outline = SKColor(white: 0.18, alpha: 1)

    private let airframe: Airframe
    private let plane: Plane
    /// The ballast slider's value, which sets where the lead block sits.
    private let ballast: Double
    private var wingColour: SKColor { plane.wingPaint.skColour }
    private var bodyColour: SKColor { plane.bodyPaint.skColour }
    /// Rotating part of each control surface, keyed by panel id.
    private var controlSurfaces: [String: (node: SKNode, incidence: Double)] = [:]
    /// Lifting-surface shapes, keyed by panel id, for colouring.
    private(set) var surfaceShapes: [String: SKShapeNode] = [:]
    /// The drawing grouped into the parts it breaks into on a hard crash.
    private var fuselageParts: [SKNode] = []
    private var fuselageSpan: (front: Double, back: Double) = (0, 0)
    private var wingShape: (node: SKNode, panel: Panel)?
    private var tailGroup: (node: SKNode, panel: Panel)?

    init(airframe: Airframe, plane: Plane, ballast: Double) {
        self.airframe = airframe
        self.plane = plane
        self.ballast = ballast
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
        // The ballast: a lead block in the fuselage, drawn where the slider
        // puts it.
        // Kept inside the body, where the slider would put it outside a
        // short one.
        var leadX = Ballast.weightX(forCentreOfGravity: ballast)
        if let body = airframe.panels.first(where: { $0.role == .body }) {
            leadX = min(max(leadX, body.x - 0.5 * body.chord + 0.05), body.x + 0.5 * body.chord - 0.05)
        }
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
                let shape = airfoil(panel, thickness: 0.13, camber: 0.03, fill: wingColour)
                shape.zPosition = 3
                addChild(shape)
                surfaceShapes[panel.id] = shape
                wingShape = (node: shape as SKNode, panel: panel)
            case .tail, .canard:
                let group = SKNode()
                group.position = local(panel.x, panel.y)
                group.zPosition = 2
                addChild(group)
                if panel.role == .tail { group.addChild(fin(span: panel.span)) }
                let stabiliser = airfoil(panel, thickness: 0.10, camber: 0, fill: wingColour, atOrigin: true)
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
        body.fillColor = bodyColour
        body.strokeColor = Self.outline
        body.lineWidth = 1
        body.zPosition = 1
        addChild(body)
        fuselageParts.append(body)
        fuselageSpan = (front: front, back: back)

        // Light along the top, as if the sun is overhead, and a stripe of
        // the wing's paint down the side.
        let shine = CGMutablePath()
        shine.move(to: local(front - 0.03, 0.022))
        shine.addQuadCurve(to: local(front - 0.12, 0.040), control: local(front - 0.05, 0.038))
        shine.addLine(to: local(front - 0.42, 0.033))
        shine.addLine(to: local(front - 0.60, 0.012))
        shine.addLine(to: local(front - 0.42, 0.024))
        shine.addLine(to: local(front - 0.12, 0.030))
        shine.closeSubpath()
        let highlight = SKShapeNode(path: shine)
        highlight.fillColor = bodyColour.mixed(with: .white, amount: 0.45)
        highlight.strokeColor = .clear
        highlight.zPosition = 1.1
        addChild(highlight)
        fuselageParts.append(highlight)

        let side = CGMutablePath()
        side.move(to: local(front - 0.10, -0.006))
        side.addLine(to: local(front - 0.60, -0.004))
        side.addLine(to: local(front - 0.60, 0.004))
        side.addLine(to: local(front - 0.10, 0.010))
        side.closeSubpath()
        let stripe = SKShapeNode(path: side)
        stripe.fillColor = wingColour
        stripe.strokeColor = Self.outline.withAlphaComponent(0.5)
        stripe.lineWidth = 0.5
        stripe.zPosition = 1.2
        addChild(stripe)
        fuselageParts.append(stripe)

        let belly = CGMutablePath()
        belly.move(to: local(front - 0.08, -0.032))
        belly.addLine(to: local(front - 0.42, -0.030))
        belly.addLine(to: local(front - 0.60, -0.011))
        belly.addLine(to: local(front - 0.42, -0.024))
        belly.addLine(to: local(front - 0.08, -0.026))
        belly.closeSubpath()
        let shade = SKShapeNode(path: belly)
        shade.fillColor = bodyColour.mixed(with: .black, amount: 0.25)
        shade.strokeColor = .clear
        shade.zPosition = 1.1
        addChild(shade)
        fuselageParts.append(shade)

        let canopy = SKShapeNode(ellipseOf: CGSize(width: Units.points(0.15), height: Units.points(0.045)))
        canopy.position = local(front - 0.15, 0.040)
        canopy.fillColor = SKColor(red: 0.10, green: 0.16, blue: 0.28, alpha: 1)
        canopy.strokeColor = Self.outline
        canopy.lineWidth = 1
        canopy.zPosition = 0.5
        let glint = SKShapeNode(ellipseOf: CGSize(width: Units.points(0.05), height: Units.points(0.012)))
        glint.position = CGPoint(x: Units.points(0.03), y: Units.points(0.010))
        glint.fillColor = SKColor(white: 1, alpha: 0.55)
        glint.strokeColor = .clear
        canopy.addChild(glint)
        addChild(canopy)
        canopyNode = canopy
        addNoseFitting(at: front)
    }

    /// A lead cone on the nose, or a propeller.
    private func addNoseFitting(at front: Double) {
        switch plane.build.nose {
        case .plain:
            return
        case .weight:
            let path = CGMutablePath()
            path.move(to: local(front - 0.05, 0.030))
            path.addQuadCurve(to: local(front + 0.035, 0.0), control: local(front + 0.03, 0.028))
            path.addQuadCurve(to: local(front - 0.05, -0.030), control: local(front + 0.03, -0.028))
            path.closeSubpath()
            let cone = SKShapeNode(path: path)
            cone.fillColor = SKColor(white: 0.30, alpha: 1)
            cone.strokeColor = Self.outline
            cone.lineWidth = 1
            cone.zPosition = 1.5
            addChild(cone)
            noseNodes = [cone]
        case .propeller:
            let spinner = SKShapeNode(ellipseOf: CGSize(width: Units.points(0.05), height: Units.points(0.036)))
            spinner.position = local(front + 0.012, 0)
            spinner.fillColor = SKColor(white: 0.85, alpha: 1)
            spinner.strokeColor = Self.outline
            spinner.lineWidth = 1
            spinner.zPosition = 2
            addChild(spinner)
            noseNodes.append(spinner)
            let blade = SKShapeNode(rectOf: CGSize(width: Units.points(0.014), height: Units.points(0.22)),
                                    cornerRadius: Units.points(0.006))
            blade.position = local(front + 0.03, 0)
            blade.fillColor = SKColor(white: 0.22, alpha: 1)
            blade.strokeColor = .clear
            blade.zPosition = 2.5
            addChild(blade)
            noseNodes.append(blade)
            propellerBlade = blade
        }
    }

    private var propellerBlade: SKShapeNode?
    /// Thrown off as pieces of their own in a breakup.
    private var canopyNode: SKNode?
    private var noseNodes: [SKNode] = []

    /// Spins the propeller while the motor runs: the blade's side view
    /// shrinks and grows as it turns.
    func spinPropeller(running: Bool, time: Double) {
        guard let blade = propellerBlade else { return }
        blade.yScale = running ? CGFloat(0.25 + 0.75 * abs(cos(time * 40))) : 1
    }

    /// The fin, sized with the tail: the large tail's fin is taller and
    /// longer, in proportion to its span.
    private func fin(span: Double) -> SKNode {
        let k = span / 0.45
        let path = CGMutablePath()
        let p = { (x: Double, y: Double) in Units.point(x: x * k, y: y * k) }
        path.move(to: p(0.02, 0.010))
        path.addLine(to: p(-0.07, 0.16))
        path.addQuadCurve(to: p(-0.125, 0.155), control: p(-0.10, 0.168))
        path.addLine(to: p(-0.125, 0.010))
        path.closeSubpath()
        let fin = SKShapeNode(path: path)
        fin.fillColor = bodyColour
        fin.strokeColor = Self.outline
        fin.lineWidth = 1.2
        fin.zPosition = 0
        // A band of the wing's paint across the fin, like a squadron stripe.
        let band = CGMutablePath()
        band.move(to: p(-0.040, 0.105))
        band.addLine(to: p(-0.0575, 0.130))
        band.addLine(to: p(-0.125, 0.130))
        band.addLine(to: p(-0.125, 0.105))
        band.closeSubpath()
        let stripe = SKShapeNode(path: band)
        stripe.fillColor = wingColour
        stripe.strokeColor = .clear
        fin.addChild(stripe)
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
            shape.fillColor = wingColour.mixed(with: ReplayOverlayNode.stallRed, amount: severity)
        }
    }

    // MARK: - Crash

    /// Dust where it hits. A breakup also throws clods of grass and sends
    /// a ring out across the ground. Live only; the replay doesn't redo it.
    func runCrashPuff(breakup: Bool = false) {
        guard let parent else { return }
        if breakup { runBreakupFlair(in: parent) }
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

    private func runBreakupFlair(in parent: SKNode) {
        let ground = CGPoint(x: position.x, y: 2)
        let ring = SKShapeNode(ellipseOf: CGSize(width: 30, height: 8))
        ring.name = "crashPuff"
        ring.position = ground
        ring.strokeColor = SKColor(white: 1, alpha: 0.9)
        ring.lineWidth = 3
        ring.fillColor = .clear
        ring.zPosition = 12
        parent.addChild(ring)
        ring.run(.sequence([
            .group([.scaleX(to: 9, y: 5, duration: 0.45), .fadeOut(withDuration: 0.45)]),
            .removeFromParent()
        ]))
        // Clods of grass and earth, thrown up and falling back.
        let clodColours = [SceneryNode.groundColour,
                           SKColor(red: 0.45, green: 0.33, blue: 0.20, alpha: 1),
                           SKColor(red: 0.30, green: 0.52, blue: 0.22, alpha: 1)]
        for i in 0..<14 {
            let clod = SKShapeNode(rectOf: CGSize(width: 6 + CGFloat(i % 3) * 2, height: 4), cornerRadius: 1.5)
            clod.name = "crashPuff"
            clod.fillColor = clodColours[i % clodColours.count]
            clod.strokeColor = .clear
            clod.position = ground
            clod.zPosition = 12
            parent.addChild(clod)
            let angle = Double.pi * (0.15 + 0.7 * Double(i) / 13)
            let speed = 70.0 + Double((i * 37) % 50)
            let dx = CGFloat(cos(angle) * speed)
            let rise = CGFloat(sin(angle) * speed * 0.9)
            let up = SKAction.moveBy(x: dx * 0.5, y: rise, duration: 0.35)
            up.timingMode = .easeOut
            let down = SKAction.moveBy(x: dx * 0.5, y: -rise, duration: 0.35)
            down.timingMode = .easeIn
            clod.run(.sequence([
                .group([.sequence([up, down]), .rotate(byAngle: CGFloat(i % 2 == 0 ? 6 : -6), duration: 0.7)]),
                .fadeOut(withDuration: 0.6),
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

        // The canopy pops off, and the nose weight or propeller flies on.
        if let canopy = canopyNode {
            let x = fuselageSpan.front - 0.15
            parts.append(.init(node: piece([canopy], centreX: x, centreY: 0.040),
                               centreX: x - cgX, centreY: 0.040 - cgY,
                               halfLength: 0.075, halfHeight: 0.022,
                               kickX: 0.10, kickY: 0.60, spin: 18))
        }
        if !noseNodes.isEmpty {
            let x = fuselageSpan.front + 0.01
            parts.append(.init(node: piece(noseNodes, centreX: x, centreY: 0),
                               centreX: x - cgX, centreY: -cgY,
                               halfLength: 0.04, halfHeight: 0.03,
                               kickX: 0.30, kickY: 0.30, spin: -20))
        }

        // Splinters off the wing and the body, in both paints.
        let splinters: [(colour: SKColor, x: Double, kickX: Double, kickY: Double, spin: Double)] = [
            (wingColour, 0.00, -0.25, 0.35, 15),
            (wingColour, -0.10, 0.15, 0.40, -15),
            (bodyColour, 0.25, 0.05, 0.45, 10),
            (wingColour, 0.05, 0.25, 0.55, -18),
            (bodyColour, -0.30, -0.20, 0.50, 12),
            (bodyColour, 0.10, -0.05, 0.65, -9)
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

extension Plane.Paint {
    var skColour: SKColor {
        let c = rgb
        return SKColor(red: c.red, green: c.green, blue: c.blue, alpha: 1)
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
