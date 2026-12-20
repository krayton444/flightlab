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

    func configure(_ mission: Mission) {
        guard mission != self.mission || children.isEmpty else { return }
        self.mission = mission
        removeAllChildren()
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
        let centre = Units.points(DropTarget.x)
        let colours = [SKColor(white: 1, alpha: 0.95), SKColor(red: 0.90, green: 0.18, blue: 0.14, alpha: 0.95),
                       SKColor(white: 1, alpha: 0.95)]
        // Outermost first, so the smaller rings sit on top.
        let rings = SKNode()
        for (i, feet) in DropTarget.ringFeet.enumerated().reversed() {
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

/// The package: a little cardboard box tied with string.
@MainActor
final class PackageNode: SKNode {
    override init() {
        super.init()
        let w = Units.points(0.10), h = Units.points(0.08)
        let box = SKShapeNode(rectOf: CGSize(width: w, height: h), cornerRadius: Units.points(0.008))
        box.fillColor = SKColor(red: 0.80, green: 0.60, blue: 0.36, alpha: 1)
        box.strokeColor = AircraftNode.outline
        box.lineWidth = 1
        addChild(box)
        let string = CGMutablePath()
        string.move(to: CGPoint(x: 0, y: -h / 2))
        string.addLine(to: CGPoint(x: 0, y: h / 2))
        string.move(to: CGPoint(x: -w / 2, y: 0))
        string.addLine(to: CGPoint(x: w / 2, y: 0))
        let tie = SKShapeNode(path: string)
        tie.strokeColor = SKColor(red: 0.45, green: 0.28, blue: 0.14, alpha: 1)
        tie.lineWidth = 1.2
        addChild(tie)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }
}
