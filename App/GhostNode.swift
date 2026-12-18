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
    /// A soft disc behind the glider, screen-sized, so it can be found when
    /// the camera is pulled back and the glider is small.
    private let halo = SKShapeNode(circleOfRadius: 18)
    /// At the edge of the screen, pointing at the ghost when it's out of
    /// view: ahead, behind, above or below.
    private let pointer = SKNode()
    private let tag: TagNode
    private let pathLine = SKShapeNode()
    private let pin = SKNode()
    private let pinPole: SKSpriteNode
    private let pinTag: TagNode
    private var drawnLineScale: CGFloat = 0

    /// `label` goes on the tag over the glider: the player's colour name,
    /// or "Your best" when he's playing alone.
    init(run: GhostRun, colour: SKColor, label: String) {
        self.run = run
        self.colour = colour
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

        halo.fillColor = colour.withAlphaComponent(0.3)
        halo.strokeColor = .clear
        halo.zPosition = 1.5
        addChild(halo)
        glider.addChild(Self.silhouette(colour: colour))
        glider.alpha = 0.6
        glider.zPosition = 2
        addChild(glider)

        let disc = SKShapeNode(circleOfRadius: 13)
        disc.fillColor = colour
        disc.strokeColor = .white
        disc.lineWidth = 2
        pointer.addChild(disc)
        let arrow = CGMutablePath()
        arrow.move(to: CGPoint(x: 8, y: 0))
        arrow.addLine(to: CGPoint(x: -4, y: 6))
        arrow.addLine(to: CGPoint(x: -4, y: -6))
        arrow.closeSubpath()
        let head = SKShapeNode(path: arrow)
        head.fillColor = .white
        head.strokeColor = .clear
        pointer.addChild(head)
        pointer.zPosition = 4
        pointer.isHidden = true
        addChild(pointer)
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
        pinTag.position = CGPoint(x: 0, y: Self.tagLevelY(0))
        pin.addChild(pinTag)
        pin.position = Units.point(x: run.distance, y: 0)
        pin.zPosition = 1
        addChild(pin)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Screen points above the ground for a distance tag at `level`: pin
    /// tags that would overlap each other or his flag's go up a level.
    static func tagLevelY(_ level: Int) -> CGFloat { 48 + CGFloat(level) * 26 }
    static let tagLevelHeight: CGFloat = 26

    /// Where the pin stands, in world points.
    var pinX: CGFloat { pin.position.x }
    /// The pin tag's width on screen.
    var pinTagWidth: CGFloat { pinTag.size.width }

    func setPinTagLevel(_ level: Int) {
        pinTag.position = CGPoint(x: 0, y: Self.tagLevelY(level))
    }

    /// The glider in flight: at `time` seconds after its throw, with the tag
    /// and line sized for the camera's `scale` so they stay the same on
    /// screen. `visible` is the part of the world on screen, inside the safe
    /// area; when the ghost is outside it, a pointer at the edge shows which
    /// way it is. In the planning view there is no glider, only the path and
    /// the pin with its distance.
    func show(time: Double?, scale: CGFloat, visible: CGRect = .null) {
        if abs(drawnLineScale - scale) > 0.01 * scale {
            drawnLineScale = scale
            pathLine.lineWidth = 3 * scale
        }
        pin.setScale(scale)
        pinTag.isHidden = time != nil
        guard let time, let pose = run.pose(at: time) else {
            glider.isHidden = true
            halo.isHidden = true
            tag.isHidden = true
            pointer.isHidden = true
            return
        }
        glider.isHidden = false
        halo.isHidden = false
        tag.isHidden = false
        let at = Units.point(x: pose.x, y: max(pose.y, 0))
        glider.position = at
        glider.zRotation = CGFloat(pose.pitch)
        halo.position = at
        halo.setScale(scale)
        tag.setScale(scale)

        guard !visible.isNull, !visible.contains(at) else {
            pointer.isHidden = true
            tag.position = CGPoint(x: at.x, y: at.y + 22 * scale)
            return
        }
        let edge = CGPoint(x: min(max(at.x, visible.minX), visible.maxX),
                           y: min(max(at.y, visible.minY), visible.maxY))
        pointer.isHidden = false
        pointer.position = edge
        pointer.setScale(scale)
        pointer.zRotation = atan2(at.y - edge.y, at.x - edge.x)
        // The name goes on the inside of the pointer, clear of the edge.
        let below = edge.y >= visible.maxY - 1
        tag.position = CGPoint(x: min(max(edge.x, visible.minX + 30 * scale), visible.maxX - 30 * scale),
                               y: edge.y + (below ? -40 : 16) * scale)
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
