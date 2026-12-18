import SpriteKit

/// Another flight racing his: a see-through glider in the player's colour
/// flying a recorded best, its whole path drawn faintly, and a pin where it
/// came down with the distance on it. Its children are placed in world
/// points, so the node itself stays at the scene's origin.
@MainActor
final class GhostNode: SKNode {
    let run: GhostRun
    private let colour: SKColor
    private let glider = SKNode()
    private let tag: TagNode
    private let pathLine = SKShapeNode()
    private let pin = SKNode()
    private let pinPole: SKSpriteNode
    private let pinTag: TagNode
    private var drawnLineScale: CGFloat = 0
    /// Stacks pin tags when several ghosts land close together.
    let stackIndex: Int

    /// `label` goes on the tag over the glider: the player's colour name,
    /// or "Your best" when he's playing alone.
    init(run: GhostRun, colour: SKColor, label: String, stackIndex: Int) {
        self.run = run
        self.colour = colour
        self.stackIndex = stackIndex
        tag = TagNode(fontSize: 13, colour: colour.withAlphaComponent(0.85))
        pinTag = TagNode(fontSize: 13, colour: colour.withAlphaComponent(0.9))
        pinPole = SKSpriteNode(color: colour, size: CGSize(width: 4, height: 40))
        super.init()

        let path = CGMutablePath()
        path.addLines(between: run.path.map { Units.point(x: $0.x, y: $0.y) })
        pathLine.path = path
        pathLine.strokeColor = colour.withAlphaComponent(0.4)
        pathLine.lineCap = .round
        pathLine.lineJoin = .round
        pathLine.zPosition = 0
        addChild(pathLine)

        glider.addChild(Self.silhouette(colour: colour))
        glider.alpha = 0.55
        glider.zPosition = 2
        addChild(glider)
        tag.text = label
        tag.zPosition = 3
        addChild(tag)

        pinPole.anchorPoint = CGPoint(x: 0.5, y: 0)
        pin.addChild(pinPole)
        let knob = SKShapeNode(circleOfRadius: 6)
        knob.fillColor = colour
        knob.strokeColor = .white
        knob.lineWidth = 1.5
        knob.position = CGPoint(x: 0, y: 40)
        pin.addChild(knob)
        pinTag.text = FeetText.feet(run.distance)
        pinTag.position = CGPoint(x: 0, y: 48 + CGFloat(stackIndex) * 26)
        pin.addChild(pinTag)
        pin.position = Units.point(x: run.distance, y: 0)
        pin.zPosition = 1
        addChild(pin)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// The glider in flight: at `time` seconds after its throw, with the tag
    /// and line sized for the camera's `scale` so they stay the same on
    /// screen. In the planning view there is no glider, only the path and
    /// the pin with its distance.
    func show(time: Double?, scale: CGFloat) {
        if abs(drawnLineScale - scale) > 0.01 * scale {
            drawnLineScale = scale
            pathLine.lineWidth = 3 * scale
        }
        pin.setScale(scale)
        pinTag.isHidden = time != nil
        guard let time, let pose = run.pose(at: time) else {
            glider.isHidden = true
            tag.isHidden = true
            return
        }
        glider.isHidden = false
        tag.isHidden = false
        let at = Units.point(x: pose.x, y: max(pose.y, 0))
        glider.position = at
        glider.zRotation = CGFloat(pose.pitch)
        tag.setScale(scale)
        tag.position = CGPoint(x: at.x, y: at.y + 22 * scale)
    }

    /// A flat side-on glider shape, about the size of the real one, origin
    /// near its balance point.
    private static func silhouette(colour: SKColor) -> SKNode {
        let node = SKNode()
        let p = { (x: Double, y: Double) in Units.point(x: x + 0.05, y: y) }
        let body = CGMutablePath()
        body.move(to: p(0.33, 0))
        body.addQuadCurve(to: p(0.21, 0.045), control: p(0.33, 0.04))
        body.addLine(to: p(-0.10, 0.035))
        body.addLine(to: p(-0.66, 0.012))
        // Fin
        body.addLine(to: p(-0.70, 0.16))
        body.addLine(to: p(-0.77, 0.16))
        body.addLine(to: p(-0.77, -0.012))
        body.addLine(to: p(-0.10, -0.030))
        body.addLine(to: p(0.21, -0.040))
        body.addQuadCurve(to: p(0.33, 0), control: p(0.32, -0.035))
        body.closeSubpath()
        let hull = SKShapeNode(path: body)
        hull.fillColor = colour
        hull.strokeColor = .white
        hull.lineWidth = 1.5
        node.addChild(hull)
        let wing = SKShapeNode(ellipseOf: CGSize(width: Units.points(0.24), height: Units.points(0.035)))
        wing.position = p(-0.03, 0.035)
        wing.fillColor = colour.withAlphaComponent(0.8)
        wing.strokeColor = .white
        wing.lineWidth = 1
        node.addChild(wing)
        let stab = SKShapeNode(ellipseOf: CGSize(width: Units.points(0.13), height: Units.points(0.02)))
        stab.position = p(-0.70, 0.0)
        stab.fillColor = colour.withAlphaComponent(0.8)
        stab.strokeColor = .white
        stab.lineWidth = 1
        node.addChild(stab)
        return node
    }
}
