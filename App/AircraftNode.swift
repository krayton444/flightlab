import SpriteKit
import FlightCore

/// Side-view drawing of an airframe, built from its panels so the picture and
/// the physics can never disagree about where the surfaces are. The node's
/// origin is the centre of gravity; its zRotation is the pitch angle.
///
/// The parts are sprites (see `PlaneArt`), white art multiplied by the
/// player's paint: body paint on the fuselage and fin, wing paint on the
/// wing and stabiliser.
@MainActor
final class AircraftNode: SKNode {
    static let outline = SKColor(white: 0.18, alpha: 1)

    private let airframe: Airframe
    private let plane: Plane
    /// The ballast slider's value, which sets where the lead block sits.
    private let ballast: Double
    private var wingColour: SKColor { plane.wingPaint.skColour }
    private var bodyColour: SKColor { plane.bodyPaint.skColour }
    /// Stabiliser sprites and the rotation they sit at with the elevator
    /// centred, keyed by panel id.
    private var controlSurfaces: [String: (node: SKSpriteNode, rotation: Double)] = [:]
    /// Lifting-surface sprites, keyed by panel id, for colouring.
    private var surfaceSprites: [String: SKSpriteNode] = [:]
    private var bodySpan: (front: Double, back: Double) = (0, 0)
    private var wing: (node: SKSpriteNode, panel: Panel)?
    private var tail: (stabiliser: SKSpriteNode, fin: SKSpriteNode?, panel: Panel)?
    private var lead: SKNode?
    /// Thrown off as pieces of their own in a breakup.
    private var canopyNode: SKSpriteNode?
    private var noseNode: SKSpriteNode?
    private var propeller: SKSpriteNode?
    private var propellerSpinning = false
    private static var textures: [String: SKTexture] = [:]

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

    static func texture(_ name: String) -> SKTexture {
        if let t = textures[name] { return t }
        let t = SKTexture(imageNamed: name)
        textures[name] = t
        return t
    }

    private func colour(for paint: PlaneArt.Paint) -> SKColor? {
        switch paint {
        case .body: return bodyColour
        case .wing: return wingColour
        case .none: return nil
        }
    }

    /// A sprite for one piece of the plane, placed on this node.
    private func sprite(_ piece: PlaneArt.Piece) -> SKSpriteNode {
        let node = SKSpriteNode(texture: Self.texture(piece.image),
                                size: CGSize(width: Units.points(piece.size.width),
                                             height: Units.points(piece.size.height)))
        node.anchorPoint = piece.anchor
        node.position = local(piece.position.x, piece.position.y)
        node.zRotation = CGFloat(piece.rotation)
        node.zPosition = piece.z
        if let colour = colour(for: piece.paint) {
            node.color = colour
            node.colorBlendFactor = 1
        }
        return node
    }

    private func build() {
        if let span = PlaneArt.bodySpan(panels: airframe.panels) { bodySpan = span }
        var stabiliser: SKSpriteNode?
        var fin: SKSpriteNode?
        for piece in PlaneArt.pieces(panels: airframe.panels, nose: plane.build.nose) {
            let node = sprite(piece)
            addChild(node)
            switch piece.role {
            case .body:
                break
            case .wing:
                if let panel = airframe.panels.first(where: { $0.role == .wing }) {
                    wing = (node, panel)
                    surfaceSprites[panel.id] = node
                }
            case .stabiliser(let id):
                controlSurfaces[id] = (node, piece.rotation)
                surfaceSprites[id] = node
                stabiliser = node
            case .fin:
                fin = node
            case .canopy:
                canopyNode = node
            case .noseWeight:
                noseNode = node
            case .propeller:
                noseNode = node
                propeller = node
            }
        }
        if let stabiliser, let panel = airframe.panels.first(where: { $0.role == .tail }) {
            tail = (stabiliser, fin, panel)
        }

        // The ballast: a lead block in the fuselage, drawn where the slider
        // puts it. Kept inside the body, where the slider would put it
        // outside a short one.
        var leadX = Ballast.weightX(forCentreOfGravity: ballast)
        if let body = airframe.panels.first(where: { $0.role == .body }) {
            leadX = min(max(leadX, body.x - 0.5 * body.chord + 0.05), body.x + 0.5 * body.chord - 0.05)
        }
        let block = SKShapeNode(rectOf: CGSize(width: Units.points(0.07), height: Units.points(0.035)),
                                cornerRadius: Units.points(0.006))
        block.fillColor = SKColor(white: 0.32, alpha: 1)
        block.strokeColor = Self.outline
        block.lineWidth = 1
        block.position = local(leadX, 0.0)
        block.zPosition = 4
        addChild(block)
        lead = block
    }

    /// Swaps the propeller for its spinning blur while the motor runs.
    func spinPropeller(running: Bool, time: Double) {
        guard let propeller, running != propellerSpinning else { return }
        propellerSpinning = running
        let piece = PlaneArt.propeller(spinning: running, front: bodySpan.front)
        propeller.texture = Self.texture(piece.image)
        propeller.size = CGSize(width: Units.points(piece.size.width), height: Units.points(piece.size.height))
        propeller.anchorPoint = piece.anchor
    }

    /// The elevator only moves a few degrees, which at flying size is a
    /// fraction of a point. The drawing turns the stabiliser this many times
    /// further so he can see it answer his finger. Drawing only: the model
    /// and the replay's numbers use the real angle.
    static let drawnElevatorGain = 3.0

    var hasPropeller: Bool { propeller != nil }

    /// The bomb hung under the wing on a bomb run, on a short pylon.
    private var carriedBomb: SKNode?

    func showBomb(_ carried: Bool) {
        if carried && carriedBomb == nil {
            let rack = SKNode()
            let pylon = SKShapeNode(rectOf: CGSize(width: Units.points(0.05), height: Units.points(0.05)))
            pylon.position = local(Bomb.x, Bomb.y + Bomb.diameter / 2 + 0.02)
            pylon.fillColor = SKColor(white: 0.3, alpha: 1)
            pylon.strokeColor = AircraftNode.outline
            pylon.lineWidth = 1
            rack.addChild(pylon)
            let bomb = BombNode()
            bomb.position = local(Bomb.x, Bomb.y)
            rack.addChild(bomb)
            rack.zPosition = 2.8
            addChild(rack)
            carriedBomb = rack
        }
        carriedBomb?.isHidden = !carried
    }

    /// Where the motor's smoke comes out: under the nose, behind the
    /// propeller, in this node's points.
    var exhaustPoint: CGPoint { local(bodySpan.front - 0.10, -0.045) }

    /// The stabiliser turns with the elevator, as the model has it (drawn
    /// `drawnElevatorGain` times larger). Each lifting surface reddens as it
    /// goes past its stall break.
    func update(elevator: Double, diagnostics: [PanelDiagnostic]?) {
        for (_, surface) in controlSurfaces {
            surface.node.zRotation = CGFloat(surface.rotation + Self.drawnElevatorGain * elevator)
        }
        for (id, node) in surfaceSprites {
            let severity = diagnostics?.first { $0.panelID == id }?.stallSeverity ?? 0
            node.color = wingColour.mixed(with: ReplayOverlayNode.stallRed, amount: severity)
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

    /// A little dust kicked forward where a good landing touches the grass.
    func runLandingDust() {
        guard let parent else { return }
        for i in 0..<6 {
            let puff = SKShapeNode(circleOfRadius: Units.points(0.045))
            puff.name = "crashPuff"
            puff.fillColor = SKColor(red: 0.82, green: 0.74, blue: 0.56, alpha: 0.75)
            puff.strokeColor = .clear
            puff.position = CGPoint(x: position.x + CGFloat(i - 3) * 7, y: 3)
            puff.zPosition = 11
            parent.addChild(puff)
            let drift = CGVector(dx: 16 + CGFloat(i) * 7, dy: 6 + CGFloat(i % 3) * 5)
            puff.run(.sequence([
                .group([.move(by: drift, duration: 1.1), .scale(to: 2.8, duration: 1.1),
                        .fadeOut(withDuration: 1.1)]),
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

    /// The pieces a hard crash throws, drawn with the crash sprites: the
    /// nose, a torn middle section, the wing, the tail, the canopy, the nose
    /// fitting, the lead block and a few splinters. Each starts where that
    /// part of the glider was, in the same paint (and the same stall red).
    func breakupParts() -> [DebrisNode.Part] {
        let cgX = airframe.centreOfGravityX
        let cgY = airframe.centreOfGravityY
        var parts: [DebrisNode.Part] = []

        func crash(_ name: String, length: Double, stretch: Double = 1,
                   colour: SKColor) -> (node: SKNode, height: Double) {
            let art = PlaneArt.crashPiece(name, length: length, stretch: stretch)
            let node = SKSpriteNode(texture: Self.texture(name),
                                    size: CGSize(width: Units.points(art.size.width),
                                                 height: Units.points(art.size.height)))
            node.color = colour
            node.colorBlendFactor = 1
            let container = SKNode()
            container.addChild(node)
            return (container, art.height)
        }
        func copy(_ node: SKNode, centreX: Double, centreY: Double) -> SKNode {
            let container = SKNode()
            if let c = node.copy() as? SKNode {
                let offset = local(centreX, centreY)
                c.position = CGPoint(x: node.position.x - offset.x, y: node.position.y - offset.y)
                container.addChild(c)
            }
            return container
        }

        // Body first: the camera follows it. The middle of the fuselage
        // tears out; the nose snaps off ahead of it. Between them and the
        // tail's stub of boom they cover the whole hull, stretched
        // lengthways as far as the hull itself is.
        let front = bodySpan.front, back = bodySpan.back
        let smallTailChord = Catalog.panel(for: .tailSmall, at: 0)?.chord ?? 0.12
        let tailLength = tail.map { PlaneArt.crashLength("crash-tail") * $0.panel.chord / smallTailChord } ?? 0
        if front > back {
            let drawn = PlaneArt.crashLength("crash-nose") + PlaneArt.crashLength("crash-panel")
            let stretch = max(1, (front - back - 0.8 * tailLength) / drawn)
            let noseLength = PlaneArt.crashLength("crash-nose") * stretch
            let panelLength = PlaneArt.crashLength("crash-panel") * stretch
            let panelX = front - noseLength - 0.5 * panelLength
            let middle = crash("crash-panel", length: panelLength, stretch: stretch, colour: bodyColour)
            parts.append(.init(node: middle.node, centreX: panelX - cgX, centreY: -cgY,
                               halfLength: 0.5 * panelLength, halfHeight: 0.5 * middle.height,
                               kickX: 0, kickY: 0.10, spin: -4))
            let noseX = front - 0.5 * noseLength
            let nosePiece = crash("crash-nose", length: noseLength, stretch: stretch, colour: bodyColour)
            parts.append(.init(node: nosePiece.node, centreX: noseX - cgX, centreY: -cgY,
                               halfLength: 0.5 * noseLength, halfHeight: 0.5 * nosePiece.height,
                               kickX: 0.18, kickY: 0.25, spin: 6))
        }
        if let wing {
            let p = wing.panel
            let cx = p.x - 0.25 * p.chord
            let piece = crash("crash-wing", length: p.chord, colour: wing.node.color)
            piece.node.children.first?.zRotation = CGFloat(p.incidence)
            parts.append(.init(node: piece.node, centreX: cx - cgX, centreY: p.y - cgY,
                               halfLength: 0.5 * p.chord, halfHeight: 0.02,
                               kickX: -0.12, kickY: 0.30, spin: 8))
        }
        if tail != nil {
            // The broken tail keeps a stub of boom ahead of the fin, ending
            // where the boom ended; sized with the tail it came from.
            let length = tailLength
            let piece = crash("crash-tail", length: length, colour: bodyColour)
            let cx = back + 0.5 * length
            let cy = 0.5 * piece.height - 0.02
            parts.append(.init(node: piece.node, centreX: cx - cgX, centreY: cy - cgY,
                               halfLength: 0.5 * length, halfHeight: 0.5 * piece.height,
                               kickX: -0.15, kickY: 0.38, spin: -12))
        }

        // The canopy pops off, and the nose weight or propeller flies on.
        if let canopy = canopyNode {
            let x = front - 0.2 * (front - back)
            let y = 0.5 * PlaneArt.bodyHeight(panels: airframe.panels) + 0.03
            parts.append(.init(node: copy(canopy, centreX: x, centreY: y),
                               centreX: x - cgX, centreY: y - cgY,
                               halfLength: 0.5 * PlaneArt.canopyWidth, halfHeight: 0.045,
                               kickX: 0.10, kickY: 0.60, spin: 18))
        }
        if let nose = noseNode {
            let x = front + 0.01
            parts.append(.init(node: copy(nose, centreX: x, centreY: 0),
                               centreX: x - cgX, centreY: -cgY,
                               halfLength: 0.04, halfHeight: propeller == nil ? 0.03 : 0.11,
                               kickX: 0.30, kickY: 0.30, spin: -20))
        }
        if let lead {
            let x = Double(lead.position.x) / Double(Units.pointsPerMetre) + cgX
            parts.append(.init(node: copy(lead, centreX: x, centreY: 0),
                               centreX: x - cgX, centreY: -cgY,
                               halfLength: 0.035, halfHeight: 0.018,
                               kickX: 0.05, kickY: 0.20, spin: 7))
        }

        // Splinters off the wing and the body, in both paints.
        let splinters: [(colour: SKColor, x: Double, kickX: Double, kickY: Double, spin: Double)] = [
            (wingColour, 0.00, -0.25, 0.35, 15),
            (bodyColour, 0.25, 0.05, 0.45, 10),
            (wingColour, 0.05, 0.25, 0.55, -18),
            (bodyColour, -0.30, -0.20, 0.50, 12)
        ]
        for (colour, x, kickX, kickY, spin) in splinters {
            let shard = SKShapeNode(rectOf: CGSize(width: Units.points(0.06), height: Units.points(0.016)),
                                    cornerRadius: 1)
            shard.fillColor = colour.mixed(with: .white, amount: 0.15)
            shard.strokeColor = Self.outline
            shard.lineWidth = 1
            let container = SKNode()
            container.addChild(shard)
            parts.append(.init(node: container, centreX: x - cgX, centreY: -cgY,
                               halfLength: 0.03, halfHeight: 0.008,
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
