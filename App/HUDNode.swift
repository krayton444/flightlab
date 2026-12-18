import SpriteKit

/// Child-facing readouts: meters, not numbers.
@MainActor
final class HUDNode: SKNode {
    private let altitudeBar = MeterBar(title: "height", fill: SKColor(red: 0.25, green: 0.75, blue: 0.45, alpha: 1))
    private let speedBar = MeterBar(title: "speed", fill: SKColor(red: 0.98, green: 0.72, blue: 0.20, alpha: 1))
    private let stickGauge = StickGauge()
    private var maxAltitude = 40.0
    private var maxSpeed = 20.0
    private var stallSpeed = 0.0

    override init() {
        super.init()
        addChild(altitudeBar)
        addChild(speedBar)
        addChild(stickGauge)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func configure(maxAltitude: Double, maxSpeed: Double, stallSpeed: Double) {
        self.maxAltitude = maxAltitude
        self.maxSpeed = maxSpeed
        self.stallSpeed = stallSpeed
        // The slow end of the speed meter is shaded: below here the wing can't
        // hold the glider up.
        speedBar.setWarningBand(upTo: stallSpeed / maxSpeed)
    }

    func layout(in size: CGSize) {
        let left = -size.width / 2 + 44
        let barHeight = min(260, size.height * 0.36)
        altitudeBar.layout(height: barHeight)
        speedBar.layout(height: barHeight)
        stickGauge.layout(height: barHeight)
        let y = size.height / 2 - 36 - barHeight / 2
        altitudeBar.position = CGPoint(x: left, y: y)
        speedBar.position = CGPoint(x: left + 62, y: y)
        stickGauge.position = CGPoint(x: size.width / 2 - 60, y: y)
    }

    func update(altitude a: Double, speed v: Double, stick: Double) {
        altitudeBar.setFraction(a / maxAltitude)
        speedBar.setFraction(v / maxSpeed, warning: v < stallSpeed)
        stickGauge.setStick(stick)
    }
}

@MainActor
final class MeterBar: SKNode {
    static let width: CGFloat = 26

    private let track = SKShapeNode()
    private let fill = SKSpriteNode()
    private let warningBand = SKSpriteNode()
    private let label = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let normalColour: SKColor
    private var height: CGFloat = 240
    private var warningFraction: CGFloat = 0

    init(title: String, fill colour: SKColor) {
        normalColour = colour
        super.init()
        track.fillColor = SKColor(white: 0, alpha: 0.28)
        track.strokeColor = SKColor(white: 1, alpha: 0.85)
        track.lineWidth = 2
        addChild(track)

        warningBand.color = SKColor(red: 0.9, green: 0.15, blue: 0.1, alpha: 0.35)
        warningBand.anchorPoint = CGPoint(x: 0.5, y: 0)
        warningBand.isHidden = true
        addChild(warningBand)

        fill.color = colour
        fill.anchorPoint = CGPoint(x: 0.5, y: 0)
        addChild(fill)

        label.text = title
        label.fontSize = 17
        label.fontColor = .white
        label.verticalAlignmentMode = .top
        addChild(label)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func layout(height: CGFloat) {
        self.height = height
        let rect = CGRect(x: -Self.width / 2, y: -height / 2, width: Self.width, height: height)
        track.path = CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        fill.position = CGPoint(x: 0, y: -height / 2 + 3)
        warningBand.position = fill.position
        warningBand.size = CGSize(width: Self.width - 6, height: (height - 6) * warningFraction)
        label.position = CGPoint(x: 0, y: -height / 2 - 8)
    }

    func setWarningBand(upTo fraction: Double) {
        warningFraction = CGFloat(min(1, max(0, fraction)))
        warningBand.isHidden = warningFraction <= 0
        layout(height: height)
    }

    func setFraction(_ f: Double, warning: Bool = false) {
        let clamped = CGFloat(min(1, max(0, f)))
        fill.size = CGSize(width: Self.width - 6, height: (height - 6) * clamped)
        fill.color = warning ? SKColor(red: 0.92, green: 0.22, blue: 0.15, alpha: 1) : normalColour
    }
}

/// Where the finger is holding the stick. Up is nose up.
@MainActor
final class StickGauge: SKNode {
    private let slot = SKShapeNode()
    private let knob = SKShapeNode(circleOfRadius: 15)
    private let up = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private let down = SKLabelNode(fontNamed: "AvenirNext-Bold")
    private var height: CGFloat = 240

    override init() {
        super.init()
        slot.fillColor = SKColor(white: 0, alpha: 0.25)
        slot.strokeColor = SKColor(white: 1, alpha: 0.85)
        slot.lineWidth = 2
        addChild(slot)
        knob.fillColor = .white
        knob.strokeColor = SKColor(white: 0.2, alpha: 1)
        knob.lineWidth = 2
        addChild(knob)
        for (node, text) in [(up, "nose up"), (down, "nose down")] {
            node.text = text
            node.fontSize = 15
            node.fontColor = .white
            addChild(node)
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func layout(height: CGFloat) {
        self.height = height
        let rect = CGRect(x: -9, y: -height / 2, width: 18, height: height)
        slot.path = CGPath(roundedRect: rect, cornerWidth: 9, cornerHeight: 9, transform: nil)
        up.position = CGPoint(x: 0, y: height / 2 + 10)
        up.verticalAlignmentMode = .bottom
        down.position = CGPoint(x: 0, y: -height / 2 - 10)
        down.verticalAlignmentMode = .top
    }

    func setStick(_ stick: Double) {
        knob.position = CGPoint(x: 0, y: CGFloat(stick) * (height / 2 - 15))
    }
}
