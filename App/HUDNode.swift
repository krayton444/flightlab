import SpriteKit
import UIKit

/// Child-facing readouts: meters first, with how far and how high in feet
/// beside them.
@MainActor
final class HUDNode: SKNode {
    private let altitudeBar = MeterBar(title: "altitude", fill: SKColor(red: 0.25, green: 0.75, blue: 0.45, alpha: 1))
    private let speedBar = MeterBar(title: "speed", fill: SKColor(red: 0.98, green: 0.72, blue: 0.20, alpha: 1))
    private let stickGauge = StickGauge()
    private let readout = DistanceReadout()
    private var maxAltitude = 40.0
    private var maxSpeed = 20.0
    private var stallSpeed = 0.0

    override init() {
        super.init()
        addChild(altitudeBar)
        addChild(speedBar)
        addChild(stickGauge)
        addChild(readout)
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

    /// Lays the meters out inside the safe area (clear of the camera cutout,
    /// the rounded corners and the home indicator) and out from under any
    /// SwiftUI card or bar on screen.
    ///
    /// - Parameters:
    ///   - size: the scene size, in points.
    ///   - safe: the safe-area insets, in points.
    ///   - avoiding: frames of overlays in view coordinates (origin top left,
    ///     y down), which is what SwiftUI reports.
    /// The height and speed meters with their titles, in view coordinates
    /// (origin top left), as last laid out.
    private(set) var leftBlock: CGRect = .zero
    /// The stick gauge and its labels, in view coordinates.
    private(set) var rightBlock: CGRect = .zero
    /// The distance and altitude in feet, in view coordinates.
    private(set) var readoutBlock: CGRect = .zero

    func layout(in size: CGSize, safe: UIEdgeInsets, avoiding obstacles: [CGRect]) {
        let margin: CGFloat = 16
        // Room the labels need: "nose up" above the stick, the meter titles
        // and "nose down" below.
        let labelAbove: CGFloat = 30
        let labelBelow: CGFloat = 30

        // Horizontal centres, in view coordinates. Offsets are half the
        // widest label so the text, not just the bar, clears the edge.
        let leftEdge = safe.left + margin
        let rightEdge = size.width - safe.right - margin
        let altitudeX = leftEdge + 36
        let speedX = altitudeX + 72
        let stickX = rightEdge - 40
        let leftSpan = (altitudeX - 38) ... (speedX + 30)
        let rightSpan = (stickX - 42) ... (stickX + 42)

        // Vertical band the meters may use.
        var top = safe.top + margin
        var bottom = size.height - safe.bottom - margin
        for rect in obstacles where !rect.isEmpty {
            let overlaps = rect.minX < leftSpan.upperBound && rect.maxX > leftSpan.lowerBound
                || rect.minX < rightSpan.upperBound && rect.maxX > rightSpan.lowerBound
            guard overlaps else { continue }
            if rect.midY < size.height / 2 {
                top = max(top, rect.maxY + 8)
            } else {
                bottom = min(bottom, rect.minY - 8)
            }
        }

        // Tall on an iPad, shorter on an upright phone so a card in the middle
        // of the screen doesn't cover the meters' titles.
        let safeHeight = size.height - safe.top - safe.bottom
        let safeWidth = size.width - safe.left - safe.right
        var barHeight = min(260, safeHeight * 0.36)
        if size.height > size.width { barHeight = min(barHeight, safeWidth * 0.42) }
        barHeight = max(60, min(barHeight, bottom - top - labelAbove - labelBelow))

        altitudeBar.layout(height: barHeight)
        speedBar.layout(height: barHeight)
        stickGauge.layout(height: barHeight)

        // To scene coordinates: origin at the centre, y up.
        let centreY = top + labelAbove + barHeight / 2
        leftBlock = CGRect(x: leftSpan.lowerBound, y: top,
                           width: leftSpan.upperBound - leftSpan.lowerBound,
                           height: labelAbove + barHeight + labelBelow)
        rightBlock = CGRect(x: rightSpan.lowerBound, y: top,
                            width: rightSpan.upperBound - rightSpan.lowerBound,
                            height: labelAbove + barHeight + labelBelow)
        let y = size.height / 2 - centreY
        altitudeBar.position = CGPoint(x: altitudeX - size.width / 2, y: y)
        speedBar.position = CGPoint(x: speedX - size.width / 2, y: y)
        stickGauge.position = CGPoint(x: stickX - size.width / 2, y: y)

        // Feet: across the top between the meters and the stick where it
        // fits, otherwise stacked under the stick gauge.
        let gap = (leftSpan.upperBound + 12) ... (rightSpan.lowerBound - 12)
        let wide = DistanceReadout.wideSize
        let readoutFrame: CGRect
        readoutStacked = gap.upperBound - gap.lowerBound < wide.width
        if !readoutStacked {
            readout.layout(stacked: false)
            readoutFrame = CGRect(x: (gap.lowerBound + gap.upperBound - wide.width) / 2, y: top,
                                  width: wide.width, height: wide.height)
        } else {
            readout.layout(stacked: true)
            let tall = DistanceReadout.stackedSize
            readoutFrame = CGRect(x: min(stickX - tall.width / 2, rightEdge - tall.width),
                                  y: rightBlock.maxY + 10, width: tall.width, height: tall.height)
        }
        readoutBlock = readoutFrame
        readout.position = CGPoint(x: readoutFrame.midX - size.width / 2,
                                   y: size.height / 2 - readoutFrame.midY)
    }

    /// True when the feet readout is stacked under the stick gauge (an
    /// upright phone), where in the replay it would sit on the glider's
    /// angle wedge.
    private(set) var readoutStacked = false

    /// The scene hides the readout under the end card, which has the
    /// numbers, and in the replay when it's stacked.
    var showsReadout = true {
        didSet { readout.isHidden = !showsReadout }
    }

    func update(altitude a: Double, distance: Double, speed v: Double, stick: Double) {
        readout.set(distance: distance, altitude: a)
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

/// How far and how high, in feet: a caption and a number for each, side by
/// side across the top, or one above the other where it's narrow.
@MainActor
final class DistanceReadout: SKNode {
    static let wideSize = CGSize(width: 196, height: 52)
    static let stackedSize = CGSize(width: 96, height: 94)

    private let background = SKShapeNode()
    private let distanceCaption = DistanceReadout.caption("distance")
    private let altitudeCaption = DistanceReadout.caption("altitude")
    private let distanceValue = DistanceReadout.value()
    private let altitudeValue = DistanceReadout.value()
    private var shownDistance = -1
    private var shownAltitude = -1

    override init() {
        super.init()
        background.fillColor = SKColor(white: 0, alpha: 0.3)
        background.strokeColor = .clear
        addChild(background)
        for node in [distanceCaption, altitudeCaption, distanceValue, altitudeValue] { addChild(node) }
        layout(stacked: false)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private static func caption(_ text: String) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: "AvenirNext-DemiBold")
        label.text = text
        label.fontSize = 13
        label.fontColor = SKColor(white: 1, alpha: 0.85)
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }

    private static func value() -> SKLabelNode {
        let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
        label.fontSize = 19
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        return label
    }

    func layout(stacked: Bool) {
        let size = stacked ? Self.stackedSize : Self.wideSize
        background.path = CGPath(roundedRect: CGRect(x: -size.width / 2, y: -size.height / 2,
                                                     width: size.width, height: size.height),
                                 cornerWidth: 14, cornerHeight: 14, transform: nil)
        if stacked {
            distanceCaption.position = CGPoint(x: 0, y: 34)
            distanceValue.position = CGPoint(x: 0, y: 15)
            altitudeCaption.position = CGPoint(x: 0, y: -12)
            altitudeValue.position = CGPoint(x: 0, y: -31)
        } else {
            let column = size.width / 4
            distanceCaption.position = CGPoint(x: -column, y: 12)
            distanceValue.position = CGPoint(x: -column, y: -9)
            altitudeCaption.position = CGPoint(x: column, y: 12)
            altitudeValue.position = CGPoint(x: column, y: -9)
        }
    }

    /// In metres; shown in whole feet.
    func set(distance: Double, altitude: Double) {
        let d = Int(Feet.fromMetres(distance).rounded())
        let a = Int(Feet.fromMetres(altitude).rounded())
        if d != shownDistance {
            shownDistance = d
            distanceValue.text = FeetText.label(feet: d)
        }
        if a != shownAltitude {
            shownAltitude = a
            altitudeValue.text = FeetText.label(feet: a)
        }
    }
}
