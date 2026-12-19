import SpriteKit

/// Markers that stay the same size on screen whatever the camera's zoom.
/// They are built in screen points; the scene sets their scale to the
/// camera's every frame, which cancels the zoom.

/// A dark rounded tag with white text, for distances on the ground.
@MainActor
final class TagNode: SKNode {
    private let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let background = SKShapeNode()
    private let fontSize: CGFloat

    init(fontSize: CGFloat = 14, colour: SKColor = SKColor(white: 0, alpha: 0.5)) {
        self.fontSize = fontSize
        super.init()
        background.fillColor = colour
        background.strokeColor = .clear
        addChild(background)
        label.fontSize = fontSize
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.zPosition = 1
        addChild(label)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// The tag sits with its bottom edge on this node's origin.
    var text: String = "" {
        didSet {
            guard text != oldValue else { return }
            label.text = text
            let width = label.frame.width + fontSize
            let height = fontSize * 1.6
            label.position = CGPoint(x: 0, y: height / 2)
            background.path = CGPath(roundedRect: CGRect(x: -width / 2, y: 0, width: width, height: height),
                                     cornerWidth: height / 2, cornerHeight: height / 2, transform: nil)
        }
    }

    var size: CGSize { CGSize(width: label.frame.width + fontSize, height: fontSize * 1.6) }
}

/// A red pole on the ground every 100 ft in the planning view, with its
/// distance on a tag above when there's room for one.
@MainActor
final class RulerPole: SKNode {
    static let colour = SKColor(red: 0.85, green: 0.20, blue: 0.15, alpha: 1)
    let feet: Int
    private let pole = SKSpriteNode(color: RulerPole.colour, size: CGSize(width: 4, height: 30))
    private let tag = TagNode(fontSize: 13)

    init(feet: Int) {
        self.feet = feet
        super.init()
        pole.anchorPoint = CGPoint(x: 0.5, y: 0)
        addChild(pole)
        tag.text = FeetText.label(feet: feet)
        tag.position = CGPoint(x: 0, y: 34)
        addChild(tag)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    var showsLabel = true {
        didSet {
            tag.isHidden = !showsLabel || crowded
            pole.size = CGSize(width: showsLabel ? 4 : 3, height: showsLabel ? 30 : 16)
        }
    }

    /// Set when his flag stands close enough that the tags would overlap.
    var crowded = false {
        didSet {
            guard crowded != oldValue else { return }
            tag.isHidden = !showsLabel || crowded
        }
    }
}

/// A star flag on the course: a gold pennant on a white pole with its
/// distance on a tag. Flying past it earns a star, and it lights up.
@MainActor
final class StarFlagNode: SKNode {
    static let gold = SKColor(red: 1.0, green: 0.78, blue: 0.15, alpha: 1)
    private let pole = SKSpriteNode(color: .white, size: CGSize(width: 4, height: 56))
    private let pennant = SKShapeNode()
    private let star = SKShapeNode()
    private let base = SKShapeNode(ellipseOf: CGSize(width: 18, height: 6))
    private let tag = TagNode(fontSize: 15)
    private let litTag = TagNode(fontSize: 15, colour: StarFlagNode.gold.withAlphaComponent(0.95))

    init(feet: Int) {
        super.init()
        base.fillColor = SKColor(white: 0, alpha: 0.3)
        base.strokeColor = .clear
        addChild(base)
        pole.anchorPoint = CGPoint(x: 0.5, y: 0)
        addChild(pole)
        let flag = CGMutablePath()
        flag.move(to: CGPoint(x: 2, y: 56))
        flag.addLine(to: CGPoint(x: 34, y: 46))
        flag.addLine(to: CGPoint(x: 2, y: 36))
        flag.closeSubpath()
        pennant.path = flag
        pennant.strokeColor = .white
        pennant.lineWidth = 1.5
        addChild(pennant)
        star.path = Self.starPath(centre: CGPoint(x: 13, y: 46), radius: 6.5)
        star.strokeColor = .clear
        addChild(star)
        let text = FeetText.label(feet: feet)
        for t in [tag, litTag] {
            t.text = text
            t.position = CGPoint(x: 0, y: 62)
            addChild(t)
        }
        paint()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// He has flown past it on this flight.
    var reached = false {
        didSet {
            guard reached != oldValue else { return }
            paint()
        }
    }

    /// Unlit: white pennant, gold star, dark tag. Lit: gold pennant, white
    /// star, gold tag. Called from `init` too, where `didSet` doesn't run.
    private func paint() {
        pennant.fillColor = reached ? Self.gold : SKColor(white: 1, alpha: 0.85)
        star.fillColor = reached ? .white : Self.gold
        tag.isHidden = reached
        litTag.isHidden = !reached
    }

    /// A five-pointed star.
    static func starPath(centre: CGPoint, radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for i in 0 ..< 10 {
            let r = i.isMultiple(of: 2) ? radius : radius * 0.45
            let angle = CGFloat.pi / 2 + CGFloat(i) * .pi / 5
            let p = CGPoint(x: centre.x + r * cos(angle), y: centre.y + r * sin(angle))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}
