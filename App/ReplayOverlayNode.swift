import SpriteKit
import FlightCore

/// The teaching layer. Draws, in world space around the replayed aircraft:
///
/// - the wing's chord line and the direction the air meets it, with the angle
///   between them filled in. That angle *is* angle of attack.
/// - lift and drag arrows on every surface, scaled to force, and the weight.
///
/// Everything comes straight from `PanelDiagnostic`; nothing is recomputed
/// here except the geometry of where to draw it.
@MainActor
final class ReplayOverlayNode: SKNode {
    static let stallRed = SKColor(red: 0.93, green: 0.16, blue: 0.12, alpha: 1)
    static let velocityColour = SKColor.white
    static let chordColour = SKColor(white: 0.12, alpha: 0.9)
    static let liftColour = SKColor(red: 0.15, green: 0.55, blue: 1.0, alpha: 1)
    static let dragColour = SKColor(red: 0.72, green: 0.30, blue: 0.92, alpha: 1)
    static let weightColour = SKColor(white: 0.25, alpha: 0.9)
    static let attachedGreen = SKColor(red: 0.20, green: 0.80, blue: 0.35, alpha: 1)
    static let nearStallOrange = SKColor(red: 1.0, green: 0.60, blue: 0.10, alpha: 1)
    static let neutralPointBlue = SKColor(red: 0.10, green: 0.35, blue: 0.95, alpha: 1)

    /// Arrow lengths. One scale for every force, so lift against weight and
    /// lift against drag are true ratios. The glider's weight draws a little
    /// shorter than its fuselage.
    static let metresPerNewton = 0.04
    static let metresPerMetrePerSecond = 0.06
    static let wedgeRadius = 0.7

    /// The replay camera's zoom, which depends on the screen. Widths are given
    /// in screen points and converted to world points at this zoom, so lines
    /// and the angle label stay the same size on screen on any device.
    var zoom: CGFloat = 0.3 {
        didSet { if zoom != oldValue { applyZoom() } }
    }

    func screen(_ points: CGFloat) -> CGFloat { points * zoom }

    /// Screen furniture, in scene coordinates, that the angle number must
    /// not sit on: the meters, the stick gauge, the key and the replay bar.
    var avoid: [CGRect] = []

    private let airframe: Airframe
    private let chordLine = SKShapeNode()
    private let angleWedge = SKShapeNode()
    private let angleLabel = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let velocityArrow = SKShapeNode()
    private let weightArrow = SKShapeNode()
    private var liftArrows: [String: SKShapeNode] = [:]
    private var dragArrows: [String: SKShapeNode] = [:]
    /// Centre of gravity and neutral point on the glider's own axis, and the
    /// gap between them: the stability margin as a distance you can see.
    private let marginLine = SKShapeNode()
    private let cgMarker = ReplayOverlayNode.makeCGMarker()
    private let npMarker = SKShapeNode()

    init(airframe: Airframe) {
        self.airframe = airframe
        super.init()

        angleWedge.strokeColor = .clear
        angleWedge.zPosition = 0
        addChild(angleWedge)

        chordLine.strokeColor = Self.chordColour
        chordLine.zPosition = 1
        addChild(chordLine)

        // Rasterised large and scaled down, so it stays sharp when zoomed.
        angleLabel.fontSize = 72
        angleLabel.verticalAlignmentMode = .center
        angleLabel.horizontalAlignmentMode = .center
        angleLabel.zPosition = 5
        addChild(angleLabel)

        for panel in airframe.panels where panel.role != .body {
            liftArrows[panel.id] = arrowNode(Self.liftColour)
            dragArrows[panel.id] = arrowNode(Self.dragColour)
        }
        weightArrow.fillColor = Self.weightColour
        weightArrow.strokeColor = .clear
        weightArrow.zPosition = 2
        addChild(weightArrow)

        marginLine.lineCap = .round
        marginLine.zPosition = 6
        addChild(marginLine)
        let diamond = CGMutablePath()
        diamond.addLines(between: [CGPoint(x: 0, y: 10), CGPoint(x: 8, y: 0), CGPoint(x: 0, y: -10), CGPoint(x: -8, y: 0)])
        diamond.closeSubpath()
        npMarker.path = diamond
        npMarker.fillColor = Self.neutralPointBlue
        npMarker.strokeColor = .white
        npMarker.zPosition = 7
        addChild(npMarker)
        cgMarker.zPosition = 8
        addChild(cgMarker)

        velocityArrow.fillColor = Self.velocityColour
        velocityArrow.strokeColor = SKColor(white: 0.2, alpha: 0.8)
        velocityArrow.zPosition = 4
        addChild(velocityArrow)
        applyZoom()
    }

    private func applyZoom() {
        chordLine.lineWidth = screen(3)
        angleLabel.setScale(screen(26) / 72)
        velocityArrow.lineWidth = screen(1.5)
        cgMarker.setScale(screen(1))
        npMarker.setScale(screen(1))
        npMarker.lineWidth = 2
        marginLine.lineWidth = screen(5)
    }

    /// The usual centre-of-gravity symbol: a circle in black and white
    /// quarters, 10 points across before scaling.
    static func makeCGMarker() -> SKNode {
        let node = SKNode()
        let r: CGFloat = 10
        for q in 0..<4 {
            let wedge = CGMutablePath()
            wedge.move(to: .zero)
            wedge.addArc(center: .zero, radius: r, startAngle: CGFloat(q) * .pi / 2,
                         endAngle: CGFloat(q + 1) * .pi / 2, clockwise: false)
            wedge.closeSubpath()
            let shape = SKShapeNode(path: wedge)
            shape.fillColor = q % 2 == 0 ? .black : .white
            shape.strokeColor = .clear
            node.addChild(shape)
        }
        let ring = SKShapeNode(circleOfRadius: r)
        ring.strokeColor = .black
        ring.lineWidth = 1.5
        node.addChild(ring)
        return node
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private func arrowNode(_ colour: SKColor) -> SKShapeNode {
        let node = SKShapeNode()
        node.fillColor = colour
        node.strokeColor = .clear
        node.zPosition = 3
        addChild(node)
        return node
    }

    func update(state: FlightState, diagnostics: [PanelDiagnostic], elevator: Double) {
        let cg = Units.point(x: state.x, y: max(state.y, 0))
        let pitch = state.pitch

        /// Body-frame panel position to world points.
        func world(_ panel: Panel) -> CGPoint {
            let dx = panel.x - airframe.centreOfGravityX
            let dy = panel.y - airframe.centreOfGravityY
            let c = cos(pitch), s = sin(pitch)
            return CGPoint(x: cg.x + Units.points(dx * c - dy * s),
                           y: cg.y + Units.points(dx * s + dy * c))
        }

        for panel in airframe.panels {
            guard let d = diagnostics.first(where: { $0.panelID == panel.id }) else { continue }
            let at = world(panel)
            let flow = pitch + d.localFlowAngle

            if panel.role != .body {
                liftArrows[panel.id]?.path = Self.arrow(
                    from: at, angle: flow + .pi / 2, length: Units.points(d.lift * Self.metresPerNewton), width: screen(9))
                dragArrows[panel.id]?.path = Self.arrow(
                    from: at, angle: flow + .pi, length: Units.points(d.drag * Self.metresPerNewton), width: screen(8))
            }

            guard panel.role == .wing else { continue }

            // Chord line through the wing, well past both edges.
            let chordAngle = pitch + panel.incidence
            let dir = CGVector(dx: cos(chordAngle), dy: sin(chordAngle))
            let reach = Units.points(0.8)
            let chord = CGMutablePath()
            chord.move(to: CGPoint(x: at.x - dir.dx * reach, y: at.y - dir.dy * reach))
            chord.addLine(to: CGPoint(x: at.x + dir.dx * reach, y: at.y + dir.dy * reach))
            chordLine.path = chord.copy(dashingWithPhase: 0, lengths: [screen(14), screen(8)])

            // Where the air is going relative to the wing, and the angle from
            // that to the chord: angle of attack, drawn as an angle.
            velocityArrow.path = Self.arrow(
                from: at, angle: flow,
                length: Units.points(d.localSpeed * Self.metresPerMetrePerSecond), width: screen(9))

            var alpha = d.angleOfAttack.truncatingRemainder(dividingBy: 2 * .pi)
            if alpha > .pi { alpha -= 2 * .pi }
            if alpha < -.pi { alpha += 2 * .pi }
            let wedge = CGMutablePath()
            wedge.move(to: at)
            wedge.addArc(center: at, radius: Units.points(Self.wedgeRadius),
                         startAngle: CGFloat(flow), endAngle: CGFloat(flow + alpha),
                         clockwise: alpha < 0)
            wedge.closeSubpath()
            angleWedge.path = wedge
            let colour = Self.wedgeColour(alpha: abs(alpha), stallAngle: panel.stallAngle,
                                          severity: d.stallSeverity)
            angleWedge.fillColor = colour.withAlphaComponent(0.7)

            // The number, out past the wedge, so "angle of attack" is a thing
            // you can read off as well as see.
            let mid = flow + alpha / 2
            let labelRadius = Units.points(Self.wedgeRadius + 0.3)
            angleLabel.text = "\(Int((alpha * 180 / .pi).rounded()))°"
            angleLabel.position = CGPoint(x: at.x + CGFloat(cos(mid)) * labelRadius,
                                          y: at.y + CGFloat(sin(mid)) * labelRadius)
            // Behind the stick gauge or a meter, it goes to the other side of
            // the wing instead.
            if avoid.contains(where: { $0.intersects(angleLabel.frame) }) {
                angleLabel.position = CGPoint(x: at.x - CGFloat(cos(mid)) * labelRadius,
                                              y: at.y - CGFloat(sin(mid)) * labelRadius)
            }
            angleLabel.fontColor = colour.mixed(with: .black, amount: 0.25)
        }

        // CG at the state's position; the neutral point along the body axis.
        let np = airframe.neutralPointX - airframe.centreOfGravityX
        let npPoint = CGPoint(x: cg.x + Units.points(np * cos(pitch)), y: cg.y + Units.points(np * sin(pitch)))
        cgMarker.position = cg
        cgMarker.zRotation = CGFloat(pitch)
        npMarker.position = npPoint
        npMarker.zRotation = CGFloat(pitch)
        let margin = CGMutablePath()
        margin.move(to: cg)
        margin.addLine(to: npPoint)
        marginLine.path = margin
        marginLine.strokeColor = Self.marginColour(for: airframe).withAlphaComponent(0.85)

        let weight = airframe.mass * Physics.gravity
        weightArrow.path = Self.arrow(from: cg, angle: -.pi / 2,
                                      length: Units.points(weight * Self.metresPerNewton), width: screen(9))
    }

    /// Green with a healthy gap between the balance point and the neutral
    /// point, orange where the gap is as small as the reference glider's
    /// when it starts to porpoise, red where it is as small as when it
    /// departs. The gap, not the parts, is what decides it.
    static func marginColour(for airframe: Airframe) -> SKColor {
        let margin = airframe.staticMargin
        if margin < departureMargin { return stallRed }
        if margin < porpoiseMargin { return nearStallOrange }
        return attachedGreen
    }
    static let departureMargin =
        Catalog.referenceGlider(centreOfGravityX: Catalog.ballastDepartureThreshold).staticMargin
    static let porpoiseMargin =
        Catalog.referenceGlider(centreOfGravityX: GameModel.porpoiseThreshold).staticMargin

    /// Green while the flow is well attached, orange approaching the break,
    /// red as it separates.
    static func wedgeColour(alpha: Double, stallAngle: Double, severity: Double) -> SKColor {
        if severity > 0 { return nearStallOrange.mixed(with: stallRed, amount: 0.3 + 0.7 * severity) }
        let approach = (alpha / stallAngle - 0.6) / 0.4
        return attachedGreen.mixed(with: nearStallOrange, amount: approach)
    }

    /// Filled arrow from `start`, pointing along `angle`. Negative length
    /// points it the other way, which is how a downward tail load shows.
    static func arrow(from start: CGPoint, angle: Double, length: CGFloat, width: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let magnitude = abs(length)
        guard magnitude > 1 else { return path }
        let a = length < 0 ? angle + .pi : angle
        let head = min(magnitude * 0.45, width * 2.6)
        let shaft = magnitude - head
        let half = width / 2
        let points: [CGPoint] = [
            CGPoint(x: 0, y: half), CGPoint(x: shaft, y: half), CGPoint(x: shaft, y: half * 2.4),
            CGPoint(x: magnitude, y: 0),
            CGPoint(x: shaft, y: -half * 2.4), CGPoint(x: shaft, y: -half), CGPoint(x: 0, y: -half)
        ]
        let transform = CGAffineTransform(translationX: start.x, y: start.y).rotated(by: CGFloat(a))
        path.addLines(between: points, transform: transform)
        path.closeSubpath()
        return path
    }
}
