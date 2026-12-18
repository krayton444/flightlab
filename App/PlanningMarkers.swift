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

/// Where he guessed it would land: an orange flag on the ground with the
/// distance on it.
@MainActor
final class GuessFlagNode: SKNode {
    private let pole = SKSpriteNode(color: .white, size: CGSize(width: 4, height: 56))
    private let pennant = SKShapeNode()
    private let base = SKShapeNode(ellipseOf: CGSize(width: 18, height: 6))
    private let tag = TagNode(fontSize: 16, colour: FlightScene.guessColour.withAlphaComponent(0.92))

    override init() {
        super.init()
        base.fillColor = SKColor(white: 0, alpha: 0.3)
        base.strokeColor = .clear
        addChild(base)
        pole.anchorPoint = CGPoint(x: 0.5, y: 0)
        addChild(pole)
        let flag = CGMutablePath()
        flag.move(to: CGPoint(x: 2, y: 56))
        flag.addLine(to: CGPoint(x: 30, y: 47))
        flag.addLine(to: CGPoint(x: 2, y: 38))
        flag.closeSubpath()
        pennant.path = flag
        pennant.fillColor = FlightScene.guessColour
        pennant.strokeColor = .white
        pennant.lineWidth = 1.5
        addChild(pennant)
        tag.position = CGPoint(x: 0, y: 62)
        addChild(tag)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    var text: String {
        get { tag.text }
        set { tag.text = newValue }
    }
}
