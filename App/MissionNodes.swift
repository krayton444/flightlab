import SpriteKit
import FlightCore

/// What a mission puts on the course: the landing strip, or the drop
/// target's rings. Their lengths are true to scale along the ground; their
/// thickness and the poles keep one size on screen, like the star flags.
@MainActor
final class MissionMarkers: SKNode {
    private(set) var mission: Mission = .distance
    /// Things that keep their size on screen: scaled by the camera's scale.
    private var screenSized: [SKNode] = []
    /// Flat things on the grass: only their height follows the camera.
    private var flat: [SKNode] = []
    private var scale: CGFloat = 1
    /// The old shed on the bomb run's target.
    private(set) var shed: ShedNode?
    /// The target's pole, only on the zoomed-out course: up close the shed
    /// marks the spot.
    private var targetPole: SKNode?
    /// The bomb-run stage the target is built for.
    private(set) var stage = BombStage.number(1)
    /// Stage 4's truck, which drives off down the road.
    private(set) var truck: TruckNode?
    /// Windsocks on the cliff top and short of the target, on a windy stage.
    private var windsocks: [WindsockNode] = []

    func configure(_ mission: Mission, stage: BombStage) {
        guard mission != self.mission || stage != self.stage || children.isEmpty else { return }
        self.mission = mission
        self.stage = stage
        removeAllChildren()
        shed = nil
        truck = nil
        targetPole = nil
        windsocks.removeAll()
        screenSized.removeAll()
        flat.removeAll()
        switch mission {
        case .distance:
            break
        case .strip:
            buildStrip()
        case .drop:
            buildTarget()
        }
        update(scale: scale)
    }

    func update(scale: CGFloat) {
        self.scale = scale
        for node in screenSized { node.setScale(scale) }
        for node in flat { node.yScale = scale }
        targetPole?.isHidden = scale < 4
    }

    private func buildStrip() {
        let start = Units.points(LandingStrip.start), end = Units.points(LandingStrip.end)
        // Packed earth with white dashes down the middle, 8 points deep.
        let strip = SKNode()
        let earth = SKSpriteNode(color: SKColor(red: 0.62, green: 0.52, blue: 0.38, alpha: 1),
                                 size: CGSize(width: end - start, height: 8))
        earth.anchorPoint = CGPoint(x: 0, y: 1)
        earth.position = CGPoint(x: start, y: 1)
        strip.addChild(earth)
        let dashes = 12
        for i in 0..<dashes {
            let dash = SKSpriteNode(color: SKColor(white: 1, alpha: 0.85),
                                    size: CGSize(width: (end - start) / CGFloat(dashes) * 0.5, height: 1.6))
            dash.anchorPoint = CGPoint(x: 0, y: 0.5)
            dash.position = CGPoint(x: start + (end - start) * (CGFloat(i) + 0.25) / CGFloat(dashes), y: -3)
            strip.addChild(dash)
        }
        strip.zPosition = 1
        addChild(strip)
        flat.append(strip)
        // An orange pole and windsock at each end.
        for x in [start, end] {
            let pole = Self.pole(colour: SKColor(red: 1.0, green: 0.50, blue: 0.10, alpha: 1))
            pole.position = CGPoint(x: x, y: 0)
            addChild(pole)
            screenSized.append(pole)
        }
    }

    private func buildTarget() {
        if stage.hasWind {
            for (x, y) in [(-2.5, stage.cliffHeight), (stage.targetStartX - 25, 0)] {
                let sock = WindsockNode()
                sock.position = Units.point(x: x, y: y)
                addChild(sock)
                screenSized.append(sock)
                windsocks.append(sock)
            }
        }
        if stage.isTruck {
            buildTruck()
            return
        }
        let centre = Units.points(stage.targetStartX)
        let colours = [SKColor(white: 1, alpha: 0.95), SKColor(red: 0.90, green: 0.18, blue: 0.14, alpha: 0.95),
                       SKColor(white: 1, alpha: 0.95)]
        // Outermost first, so the smaller rings sit on top.
        let rings = SKNode()
        for (i, feet) in stage.ringFeet.enumerated().reversed() {
            let r = Units.points(Feet.toMetres(feet))
            let ring = SKShapeNode(ellipseOf: CGSize(width: 2 * r, height: 8))
            ring.fillColor = colours[i]
            ring.strokeColor = SKColor(white: 0, alpha: 0.25)
            ring.lineWidth = 0.5
            ring.position = CGPoint(x: centre, y: 0)
            rings.addChild(ring)
        }
        let bull = SKShapeNode(ellipseOf: CGSize(width: Units.points(Feet.toMetres(4)), height: 3))
        bull.fillColor = SKColor(red: 0.90, green: 0.18, blue: 0.14, alpha: 1)
        bull.strokeColor = .clear
        bull.position = CGPoint(x: centre, y: 0)
        rings.addChild(bull)
        rings.zPosition = 1
        addChild(rings)
        flat.append(rings)
        let pole = Self.pole(colour: SKColor(red: 0.90, green: 0.18, blue: 0.14, alpha: 1))
        pole.position = CGPoint(x: centre, y: 0)
        addChild(pole)
        screenSized.append(pole)
        targetPole = pole
        let shed = ShedNode()
        shed.position = CGPoint(x: centre, y: 0)
        shed.setScale(CGFloat(stage.shedScale))
        shed.zPosition = 3
        addChild(shed)
        self.shed = shed
    }

    /// The truck, with a pole that rides along with it for the zoomed-out view.
    private func buildTruck() {
        let truck = TruckNode()
        truck.zPosition = 3
        addChild(truck)
        self.truck = truck
        let pole = Self.pole(colour: SKColor(red: 0.90, green: 0.18, blue: 0.14, alpha: 1))
        addChild(pole)
        screenSized.append(pole)
        targetPole = pole
        placeTarget(x: stage.targetStartX)
    }

    /// Moves the truck (and its pole) to `x` metres along the road.
    func placeTarget(x: Double) {
        guard let truck else { return }
        let point = Units.point(x: x, y: 0)
        truck.position = point
        targetPole?.position = point
    }

    /// Points the windsocks for this throw's wind.
    func setWind(_ windX: Double) {
        for sock in windsocks { sock.setWind(windX, full: stage.windSpeed) }
    }

    /// A white pole with a coloured pennant, 46 points tall.
    private static func pole(colour: SKColor) -> SKNode {
        let node = SKNode()
        let stick = SKSpriteNode(color: .white, size: CGSize(width: 3, height: 46))
        stick.anchorPoint = CGPoint(x: 0.5, y: 0)
        node.addChild(stick)
        let flag = CGMutablePath()
        flag.move(to: CGPoint(x: 1.5, y: 46))
        flag.addLine(to: CGPoint(x: 26, y: 40))
        flag.addLine(to: CGPoint(x: 1.5, y: 33))
        flag.closeSubpath()
        let pennant = SKShapeNode(path: flag)
        pennant.fillColor = colour
        pennant.strokeColor = SKColor(white: 0, alpha: 0.3)
        pennant.lineWidth = 1
        node.addChild(pennant)
        node.zPosition = 17
        return node
    }
}

/// The bomb: a cartoon finned practice bomb, olive with a red nose band,
/// drawn nose forward along +x.
@MainActor
final class BombNode: SKNode {
    override init() {
        super.init()
        let l = Units.points(Bomb.length), d = Units.points(Bomb.diameter)
        let olive = SKColor(red: 0.36, green: 0.42, blue: 0.24, alpha: 1)
        // Fins: one up, one down, at the tail.
        let fins = CGMutablePath()
        fins.move(to: CGPoint(x: -0.30 * l, y: 0))
        fins.addLine(to: CGPoint(x: -0.50 * l, y: 0.85 * d))
        fins.addLine(to: CGPoint(x: -0.50 * l, y: -0.85 * d))
        fins.closeSubpath()
        let finNode = SKShapeNode(path: fins)
        finNode.fillColor = SKColor(red: 0.25, green: 0.29, blue: 0.17, alpha: 1)
        finNode.strokeColor = AircraftNode.outline
        finNode.lineWidth = 1
        addChild(finNode)
        let body = SKShapeNode(rectOf: CGSize(width: 0.82 * l, height: d), cornerRadius: d / 2)
        body.position = CGPoint(x: 0.07 * l, y: 0)
        body.fillColor = olive
        body.strokeColor = AircraftNode.outline
        body.lineWidth = 1
        addChild(body)
        let band = SKShapeNode(rectOf: CGSize(width: 0.06 * l, height: d * 0.96))
        band.position = CGPoint(x: 0.34 * l, y: 0)
        band.fillColor = SKColor(red: 0.85, green: 0.15, blue: 0.10, alpha: 1)
        band.strokeColor = .clear
        addChild(band)
        let shine = SKShapeNode(rectOf: CGSize(width: 0.5 * l, height: d * 0.16), cornerRadius: d * 0.08)
        shine.position = CGPoint(x: 0.05 * l, y: 0.22 * d)
        shine.fillColor = SKColor(white: 1, alpha: 0.35)
        shine.strokeColor = .clear
        addChild(shine)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }
}

/// The old shed standing on the bomb run's target, true to scale. It does
/// something different depending on how close the bomb goes off: rocks
/// and gets scorched for one star, loses its roof and a wall for two, and
/// is flattened into a burning pile for three.
///
/// Worked out from the time since the bang, like `ExplosionNode`, so the
/// replay and its scrubber show the same thing.
@MainActor
final class ShedNode: SKNode {
    private struct Piece {
        let node: SKNode
        let rest: CGPoint
    }

    /// The parts that rock together.
    private let structure = SKNode()
    private var leftWall: Piece!
    private var rightWall: Piece!
    private var roof: Piece!
    /// Soot on each wall, faded in by the blast.
    private var scorch: [SKShapeNode] = []
    private let rubble = SKNode()
    private var flames: [SKShapeNode] = []
    private static let g = 9.81

    override init() {
        super.init()
        addChild(structure)
        let half = Units.points(DropTarget.shedHalfWidth)
        let wall = Units.points(DropTarget.shedWallHeight)
        let ridge = Units.points(DropTarget.shedRidgeHeight)

        func wallHalf(left: Bool) -> Piece {
            let node = SKNode()
            let w = half, h = wall
            let boards = SKShapeNode(rectOf: CGSize(width: w, height: h))
            boards.fillColor = SKColor(red: 0.55, green: 0.42, blue: 0.30, alpha: 1)
            boards.strokeColor = SKColor(red: 0.25, green: 0.18, blue: 0.12, alpha: 1)
            boards.lineWidth = 3
            node.addChild(boards)
            // Upright planks.
            let lines = CGMutablePath()
            for i in 1..<5 {
                let x = -w / 2 + w * CGFloat(i) / 5
                lines.move(to: CGPoint(x: x, y: -h / 2))
                lines.addLine(to: CGPoint(x: x, y: h / 2))
            }
            let planks = SKShapeNode(path: lines)
            planks.strokeColor = SKColor(red: 0.38, green: 0.28, blue: 0.19, alpha: 1)
            planks.lineWidth = 2
            node.addChild(planks)
            if left {
                // A door hanging off one hinge.
                let door = SKShapeNode(rectOf: CGSize(width: w * 0.42, height: h * 0.68))
                door.position = CGPoint(x: w * 0.12, y: -h * 0.16)
                door.zRotation = 0.06
                door.fillColor = SKColor(red: 0.30, green: 0.22, blue: 0.15, alpha: 1)
                door.strokeColor = SKColor(red: 0.18, green: 0.12, blue: 0.08, alpha: 1)
                door.lineWidth = 3
                node.addChild(door)
            } else {
                // A boarded-up window and a sign.
                let window = SKShapeNode(rectOf: CGSize(width: w * 0.42, height: h * 0.28))
                window.position = CGPoint(x: -w * 0.05, y: h * 0.14)
                window.fillColor = SKColor(white: 0.12, alpha: 1)
                window.strokeColor = SKColor(red: 0.25, green: 0.18, blue: 0.12, alpha: 1)
                window.lineWidth = 3
                node.addChild(window)
                for angle in [0.35, -0.3] {
                    let board = SKShapeNode(rectOf: CGSize(width: w * 0.55, height: h * 0.05))
                    board.position = window.position
                    board.zRotation = CGFloat(angle)
                    board.fillColor = SKColor(red: 0.70, green: 0.56, blue: 0.38, alpha: 1)
                    board.strokeColor = .clear
                    node.addChild(board)
                }
                let sign = SKShapeNode(rectOf: CGSize(width: w * 0.62, height: h * 0.14), cornerRadius: 4)
                sign.position = CGPoint(x: 0, y: -h * 0.22)
                sign.fillColor = SKColor(red: 0.95, green: 0.85, blue: 0.30, alpha: 1)
                sign.strokeColor = SKColor(white: 0.1, alpha: 1)
                sign.lineWidth = 2
                node.addChild(sign)
                let text = SKLabelNode(text: "KEEP OUT")
                text.fontName = "AvenirNext-Heavy"
                text.fontSize = h * 0.09
                text.fontColor = SKColor(white: 0.1, alpha: 1)
                text.verticalAlignmentMode = .center
                text.position = sign.position
                node.addChild(text)
            }
            let soot = SKShapeNode(rectOf: CGSize(width: w, height: h))
            soot.fillColor = SKColor(white: 0.05, alpha: 1)
            soot.strokeColor = .clear
            soot.alpha = 0
            node.addChild(soot)
            scorch.append(soot)
            let rest = CGPoint(x: (left ? -1 : 1) * w / 2, y: h / 2)
            node.position = rest
            structure.addChild(node)
            return Piece(node: node, rest: rest)
        }
        leftWall = wallHalf(left: true)
        rightWall = wallHalf(left: false)

        let roofNode = SKNode()
        let eave = half * 1.15, rise = ridge - wall
        let gable = CGMutablePath()
        gable.move(to: CGPoint(x: -eave, y: -rise / 2))
        gable.addLine(to: CGPoint(x: 0, y: rise / 2))
        gable.addLine(to: CGPoint(x: eave, y: -rise / 2))
        gable.closeSubpath()
        let roofShape = SKShapeNode(path: gable)
        roofShape.fillColor = SKColor(red: 0.50, green: 0.20, blue: 0.16, alpha: 1)
        roofShape.strokeColor = SKColor(red: 0.28, green: 0.10, blue: 0.08, alpha: 1)
        roofShape.lineWidth = 3
        roofNode.addChild(roofShape)
        // A hole where the shingles have gone.
        let hole = SKShapeNode(ellipseOf: CGSize(width: eave * 0.35, height: rise * 0.28))
        hole.position = CGPoint(x: eave * 0.35, y: -rise * 0.1)
        hole.fillColor = SKColor(white: 0.12, alpha: 1)
        hole.strokeColor = .clear
        roofNode.addChild(hole)
        let roofRest = CGPoint(x: 0, y: wall + rise / 2)
        roofNode.position = roofRest
        structure.addChild(roofNode)
        roof = Piece(node: roofNode, rest: roofRest)

        // The pile it ends as: planks at all angles on a mound.
        let mound = SKShapeNode(ellipseOf: CGSize(width: half * 2.2, height: wall * 0.45))
        mound.position = CGPoint(x: 0, y: 0)
        mound.fillColor = SKColor(red: 0.33, green: 0.25, blue: 0.18, alpha: 1)
        mound.strokeColor = .clear
        rubble.addChild(mound)
        for i in 0..<9 {
            let plank = SKShapeNode(rectOf: CGSize(width: half * (0.5 + 0.08 * CGFloat(i % 4)), height: wall * 0.05))
            plank.position = CGPoint(x: half * (-0.9 + 0.22 * CGFloat(i)), y: wall * (0.05 + 0.05 * CGFloat(i % 3)))
            plank.zRotation = CGFloat([0.5, -0.3, 0.9, -0.7, 0.2, -1.1, 0.7, -0.2, 0.4][i])
            plank.fillColor = SKColor(red: 0.55, green: 0.42, blue: 0.30, alpha: 1)
            plank.strokeColor = SKColor(red: 0.25, green: 0.18, blue: 0.12, alpha: 1)
            plank.lineWidth = 2
            rubble.addChild(plank)
        }
        rubble.alpha = 0
        addChild(rubble)

        for _ in 0..<4 {
            let flame = SKShapeNode(ellipseOf: CGSize(width: Units.points(0.35), height: Units.points(0.6)))
            flame.fillColor = SKColor(red: 1.0, green: 0.55, blue: 0.10, alpha: 0.95)
            flame.strokeColor = SKColor(red: 1.0, green: 0.85, blue: 0.25, alpha: 1)
            flame.lineWidth = 3
            flame.isHidden = true
            flame.zPosition = 1
            addChild(flame)
            flames.append(flame)
        }
        show(.none, awayFromBlast: 1, at: 0)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// A piece thrown by the blast: up and away, spinning, and gone in a
    /// puff of splinters when it comes back down to the grass.
    private func fling(_ piece: Piece, vx: Double, vy: Double, spin: Double, at t: Double) {
        let x0 = Double(Units.metres(piece.rest.x)), y0 = Double(Units.metres(piece.rest.y))
        let x = x0 + vx * t
        let y = y0 + vy * t - 0.5 * Self.g * t * t
        piece.node.position = Units.point(x: x, y: max(y, 0.3))
        piece.node.zRotation = CGFloat(spin * t)
        let down = y < 0.6 && t > 0.2
        piece.node.alpha = down ? 0 : 1
    }

    private func restore(_ piece: Piece) {
        piece.node.position = piece.rest
        piece.node.zRotation = 0
        piece.node.alpha = 1
    }

    /// Shows the shed `time` seconds after the bang (before it, or with no
    /// reaction, standing as built). `away` is +1 when the blast was short
    /// of the shed, so it is pushed forward, and -1 when it was past it.
    func show(_ reaction: DropTarget.Reaction, awayFromBlast away: Double, at time: Double) {
        let t = max(time, 0)
        let started = time > 0 && reaction != .none
        structure.position = .zero
        structure.zRotation = 0
        for piece in [leftWall!, rightWall!, roof!] { restore(piece) }
        let nearSoot = away > 0 ? scorch[0] : scorch[1]
        let farSoot = away > 0 ? scorch[1] : scorch[0]
        nearSoot.alpha = 0
        farSoot.alpha = 0
        rubble.alpha = 0
        for flame in flames { flame.isHidden = true }
        guard started else { return }

        switch reaction {
        case .none:
            break
        case .rocked:
            // Tips away on its far corner and rocks back, settling.
            let angle = -away * 0.15 * exp(-3 * t) * abs(sin(8 * t))
            let pivot = CGPoint(x: CGFloat(away) * Units.points(DropTarget.shedHalfWidth), y: 0)
            let c = cos(angle), s = sin(angle)
            structure.zRotation = CGFloat(angle)
            structure.position = CGPoint(x: pivot.x - (pivot.x * CGFloat(c) - pivot.y * CGFloat(s)),
                                         y: pivot.y - (pivot.x * CGFloat(s) + pivot.y * CGFloat(c)))
            nearSoot.alpha = CGFloat(min(0.55, t / 0.15 * 0.55))
            farSoot.alpha = CGFloat(min(0.2, t / 0.15 * 0.2))
        case .roofOff:
            fling(roof, vx: away * 3.0, vy: 8.0, spin: -away * 5, at: t)
            fling(away > 0 ? leftWall : rightWall, vx: away * 1.6, vy: 3.5, spin: -away * 3, at: t)
            farSoot.alpha = CGFloat(min(0.6, t / 0.15 * 0.6))
            showFlames(at: t, on: away > 0 ? rightWall : leftWall)
        case .flattened:
            fling(roof, vx: away * 1.5, vy: 11.0, spin: -away * 6, at: t)
            fling(leftWall, vx: -4.0, vy: 6.5, spin: 5, at: t)
            fling(rightWall, vx: 4.0, vy: 7.0, spin: -5, at: t)
            rubble.alpha = CGFloat(min(1, max(0, (t - 0.15) / 0.3)))
            showFlames(at: t, on: nil)
        }
    }

    /// Flames flickering on what's left: the standing wall's top, or the pile.
    private func showFlames(at t: Double, on piece: Piece?) {
        guard t > 0.3 else { return }
        let half = Units.points(DropTarget.shedHalfWidth)
        let wall = Units.points(DropTarget.shedWallHeight)
        for (i, flame) in flames.enumerated() {
            flame.isHidden = false
            let base: CGPoint
            if let piece {
                base = CGPoint(x: piece.rest.x + half * (-0.35 + 0.23 * CGFloat(i)), y: wall)
            } else {
                base = CGPoint(x: half * (-0.7 + 0.45 * CGFloat(i)), y: wall * 0.22)
            }
            let flicker = 1 + 0.25 * sin(t * 23 + Double(i) * 1.7)
            flame.position = CGPoint(x: base.x, y: base.y + Units.points(0.25) * CGFloat(flicker))
            flame.yScale = CGFloat(flicker)
            flame.alpha = CGFloat(min(1, (t - 0.3) / 0.2))
        }
    }
}
