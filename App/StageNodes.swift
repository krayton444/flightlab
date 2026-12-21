import SpriteKit
import FlightCore

/// Stage 4's target: a cartoon truck driving away down the road, a target
/// roundel painted on its box. Drawn facing +x (the way it drives), its
/// origin on the ground under its middle. Like the shed, it shows how close
/// the bomb came: one star scorches it and bounces it, two blow its box
/// off, three flip it over in flames.
@MainActor
final class TruckNode: SKNode {
    private let body = SKNode()
    private let cargo = SKNode()
    private var cargoRest = CGPoint.zero
    private var wheels: [SKNode] = []
    private var soot: [SKShapeNode] = []
    private var flames: [SKShapeNode] = []
    private static let g = 9.81

    override init() {
        super.init()
        addChild(body)
        let m = Units.points
        let half = BombStage.truckHalfLength, top = BombStage.truckHeight
        let clearance = 0.5, boxFront = half - 1.5

        // The box, with the roundel on its side.
        let boxWidth = boxFront + half, boxHeight = top - clearance
        let box = SKShapeNode(rectOf: CGSize(width: m(boxWidth), height: m(boxHeight)), cornerRadius: m(0.08))
        box.fillColor = SKColor(red: 0.62, green: 0.60, blue: 0.48, alpha: 1)
        box.strokeColor = SKColor(red: 0.30, green: 0.28, blue: 0.20, alpha: 1)
        box.lineWidth = 3
        cargo.addChild(box)
        for (i, r) in [0.78, 0.55, 0.30].enumerated() {
            let ring = SKShapeNode(circleOfRadius: m(r))
            ring.fillColor = i == 1 ? .white : SKColor(red: 0.90, green: 0.18, blue: 0.14, alpha: 1)
            ring.strokeColor = .clear
            cargo.addChild(ring)
        }
        let boxSoot = SKShapeNode(rectOf: CGSize(width: m(boxWidth), height: m(boxHeight)))
        boxSoot.fillColor = SKColor(white: 0.05, alpha: 1)
        boxSoot.strokeColor = .clear
        boxSoot.alpha = 0
        cargo.addChild(boxSoot)
        soot.append(boxSoot)
        cargoRest = CGPoint(x: m((boxFront - half) / 2), y: m(clearance + boxHeight / 2))
        cargo.position = cargoRest
        body.addChild(cargo)

        // The chassis under it all, and the cab in front.
        let chassis = SKShapeNode(rectOf: CGSize(width: m(2 * half), height: m(0.22)))
        chassis.position = CGPoint(x: 0, y: m(clearance - 0.05))
        chassis.fillColor = SKColor(white: 0.18, alpha: 1)
        chassis.strokeColor = .clear
        body.addChild(chassis)
        let cabWidth = half - boxFront - 0.1, cabHeight = 1.7
        let cabPath = CGMutablePath()
        let x0 = m(boxFront + 0.1), y0 = m(clearance)
        cabPath.move(to: CGPoint(x: x0, y: y0))
        cabPath.addLine(to: CGPoint(x: x0, y: y0 + m(cabHeight)))
        cabPath.addLine(to: CGPoint(x: x0 + m(cabWidth * 0.6), y: y0 + m(cabHeight)))
        cabPath.addLine(to: CGPoint(x: x0 + m(cabWidth), y: y0 + m(cabHeight * 0.55)))
        cabPath.addLine(to: CGPoint(x: x0 + m(cabWidth), y: y0))
        cabPath.closeSubpath()
        let cab = SKShapeNode(path: cabPath)
        cab.fillColor = SKColor(red: 0.85, green: 0.22, blue: 0.16, alpha: 1)
        cab.strokeColor = SKColor(red: 0.40, green: 0.08, blue: 0.06, alpha: 1)
        cab.lineWidth = 3
        body.addChild(cab)
        let window = CGMutablePath()
        window.move(to: CGPoint(x: x0 + m(cabWidth * 0.15), y: y0 + m(cabHeight * 0.55)))
        window.addLine(to: CGPoint(x: x0 + m(cabWidth * 0.15), y: y0 + m(cabHeight * 0.9)))
        window.addLine(to: CGPoint(x: x0 + m(cabWidth * 0.58), y: y0 + m(cabHeight * 0.9)))
        window.addLine(to: CGPoint(x: x0 + m(cabWidth * 0.85), y: y0 + m(cabHeight * 0.58)))
        window.closeSubpath()
        let glass = SKShapeNode(path: window)
        glass.fillColor = SKColor(red: 0.70, green: 0.88, blue: 0.98, alpha: 1)
        glass.strokeColor = SKColor(red: 0.40, green: 0.08, blue: 0.06, alpha: 1)
        glass.lineWidth = 2
        body.addChild(glass)
        let cabSoot = SKShapeNode(path: cabPath)
        cabSoot.fillColor = SKColor(white: 0.05, alpha: 1)
        cabSoot.strokeColor = .clear
        cabSoot.alpha = 0
        body.addChild(cabSoot)
        soot.append(cabSoot)

        for x in [-half + 0.8, boxFront - 0.6, half - 0.6] {
            let wheel = SKNode()
            let tyre = SKShapeNode(circleOfRadius: m(0.45))
            tyre.fillColor = SKColor(white: 0.10, alpha: 1)
            tyre.strokeColor = SKColor(white: 0.30, alpha: 1)
            tyre.lineWidth = 2
            wheel.addChild(tyre)
            let hub = SKShapeNode(rectOf: CGSize(width: m(0.5), height: m(0.12)))
            hub.fillColor = SKColor(white: 0.65, alpha: 1)
            hub.strokeColor = .clear
            wheel.addChild(hub)
            wheel.position = CGPoint(x: m(x), y: m(0.45))
            body.addChild(wheel)
            wheels.append(wheel)
        }

        for _ in 0..<3 {
            let flame = SKShapeNode(ellipseOf: CGSize(width: m(0.4), height: m(0.7)))
            flame.fillColor = SKColor(red: 1.0, green: 0.55, blue: 0.10, alpha: 0.95)
            flame.strokeColor = SKColor(red: 1.0, green: 0.85, blue: 0.25, alpha: 1)
            flame.lineWidth = 3
            flame.isHidden = true
            flame.zPosition = 1
            body.addChild(flame)
            flames.append(flame)
        }
        show(.none, awayFromBlast: 1, at: 0, distance: 0)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// The truck `time` seconds after the bang (negative: before it).
    /// `distance` is how far it has driven, metres, for its wheels.
    func show(_ reaction: DropTarget.Reaction, awayFromBlast away: Double, at time: Double, distance: Double) {
        let t = max(time, 0)
        body.position = .zero
        body.zRotation = 0
        cargo.position = cargoRest
        cargo.zRotation = 0
        cargo.alpha = 1
        for wheel in wheels { wheel.zRotation = CGFloat(-distance / 0.45) }
        for s in soot { s.alpha = 0 }
        for flame in flames { flame.isHidden = true }
        guard time > 0, reaction != .none else { return }
        let scorch = CGFloat(min(1, t / 0.15))

        switch reaction {
        case .none:
            break
        case .rocked:
            // A hop, a tilt away from the blast, and soot down one side.
            let hop = max(0, 1.2 * sin(min(t, 0.5) * .pi / 0.5)) * exp(-2 * t)
            body.position = Units.point(x: 0, y: hop)
            body.zRotation = CGFloat(-away * 0.18 * exp(-3 * t) * abs(sin(8 * t)))
            soot[0].alpha = 0.5 * scorch
            soot[1].alpha = 0.3 * scorch
        case .roofOff:
            // The box goes up and away, spinning; the cab sits there scorched.
            let x = away * 2.5 * t, y = 9.0 * t - 0.5 * Self.g * t * t
            cargo.position = CGPoint(x: cargoRest.x + Units.points(x), y: cargoRest.y + Units.points(y))
            cargo.zRotation = CGFloat(-away * 4 * t)
            cargo.alpha = y < -0.8 && t > 0.3 ? 0 : 1
            soot[1].alpha = 0.6 * scorch
            showFlames(at: t, over: 0, height: 0.6)
        case .flattened:
            // Over it goes, landing on its roof, burning. It turns about
            // its middle, so it lands upside down in the same footprint.
            let flight = 2 * 8.0 / Self.g
            let air = min(t, flight)
            let lift = max(0, 8.0 * air - 0.5 * Self.g * air * air)
            let turn = min(1, t / flight)
            let theta = -away * .pi * turn
            let c = BombStage.truckHeight / 2
            body.position = Units.point(x: away * 2.0 * air + c * sin(theta), y: lift + c - c * cos(theta))
            body.zRotation = CGFloat(theta)
            for layer in soot { layer.alpha = 0.7 * scorch }
            if turn >= 1 { showFlames(at: t, over: 0, height: -0.2) }
        }
    }

    private func showFlames(at t: Double, over x: Double, height: Double) {
        guard t > 0.3 else { return }
        for (i, flame) in flames.enumerated() {
            flame.isHidden = false
            let flicker = 1 + 0.25 * sin(t * 23 + Double(i) * 1.9)
            flame.position = Units.point(x: x + (-1.2 + 1.2 * Double(i)), y: height + 0.6 + 0.2 * flicker)
            flame.yScale = CGFloat(flicker)
            flame.alpha = CGFloat(min(1, (t - 0.3) / 0.2))
        }
    }
}

/// A windsock on a pole: the sock streams the way the wind blows, longer
/// and fuller the stronger it is, and flutters. Kept one size on screen,
/// like the poles.
@MainActor
final class WindsockNode: SKNode {
    private let sock = SKNode()

    override init() {
        super.init()
        let stick = SKSpriteNode(color: .white, size: CGSize(width: 3, height: 46))
        stick.anchorPoint = CGPoint(x: 0.5, y: 0)
        addChild(stick)
        // Five orange and white bands, narrowing to the tail.
        let bands = 5
        for i in 0..<bands {
            let x0 = CGFloat(i) * 7, x1 = x0 + 7
            let h0 = 12 - CGFloat(i) * 1.4, h1 = 12 - CGFloat(i + 1) * 1.4
            let band = CGMutablePath()
            band.move(to: CGPoint(x: x0, y: -h0 / 2))
            band.addLine(to: CGPoint(x: x0, y: h0 / 2))
            band.addLine(to: CGPoint(x: x1, y: h1 / 2))
            band.addLine(to: CGPoint(x: x1, y: -h1 / 2))
            band.closeSubpath()
            let shape = SKShapeNode(path: band)
            shape.fillColor = i % 2 == 0 ? SKColor(red: 1.0, green: 0.45, blue: 0.08, alpha: 1) : .white
            shape.strokeColor = SKColor(white: 0, alpha: 0.3)
            shape.lineWidth = 1
            sock.addChild(shape)
        }
        sock.position = CGPoint(x: 1.5, y: 40)
        addChild(sock)
        zPosition = 17
        let flutter = SKAction.sequence([
            .rotate(toAngle: -0.06, duration: 0.18),
            .rotate(toAngle: 0.05, duration: 0.22)
        ])
        sock.run(.repeatForever(flutter))
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Points the sock downwind: right for a tailwind, left for a headwind.
    func setWind(_ windX: Double, full: Double) {
        isHidden = windX == 0
        let strength = CGFloat(min(1, abs(windX) / max(full, 0.1)))
        sock.xScale = (windX >= 0 ? 1 : -1) * (0.6 + 0.4 * strength)
    }
}

/// A puff of soot round the plane when the blast rattles it.
@MainActor
final class SootPuffNode: SKNode {
    private var puffs: [(node: SKShapeNode, dx: CGFloat, dy: CGFloat)] = []

    override init() {
        super.init()
        for i in 0..<7 {
            let a = Double(i) / 7 * 2 * .pi
            let puff = SKShapeNode(circleOfRadius: Units.points(0.22))
            puff.fillColor = SKColor(white: 0.18, alpha: 1)
            puff.strokeColor = .clear
            addChild(puff)
            puffs.append((puff, CGFloat(cos(a)) * Units.points(0.45), CGFloat(sin(a)) * Units.points(0.3)))
        }
        isHidden = true
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// `time` seconds after the bang; hidden before it and once it's gone.
    func show(at time: Double) {
        let life = 1.4
        isHidden = time < 0 || time > life
        guard !isHidden else { return }
        let f = CGFloat(time / life)
        for p in puffs {
            p.node.position = CGPoint(x: p.dx * (1 + f), y: p.dy * (1 + f) + Units.points(0.6) * f)
            p.node.setScale(0.6 + 1.4 * f)
            p.node.alpha = 0.85 * (1 - f)
        }
    }
}

/// While the target is off screen on a bomb run: a red arrow at the edge
/// pointing to it, and how far ahead it is ("Shed 180 ft"). Screen space.
@MainActor
final class TargetPointerNode: SKNode {
    private let arrow = SKShapeNode()
    private let label = SKLabelNode(fontNamed: "AvenirNext-Heavy")
    private let plate = SKShapeNode()
    private var shownText = ""

    override init() {
        super.init()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 22, y: 0))
        path.addLine(to: CGPoint(x: -6, y: 13))
        path.addLine(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: -6, y: -13))
        path.closeSubpath()
        arrow.path = path
        arrow.fillColor = SKColor(red: 0.90, green: 0.18, blue: 0.14, alpha: 1)
        arrow.strokeColor = .white
        arrow.lineWidth = 2
        addChild(arrow)
        plate.fillColor = SKColor(white: 0, alpha: 0.45)
        plate.strokeColor = .clear
        addChild(plate)
        label.fontSize = 15
        label.fontColor = .white
        label.verticalAlignmentMode = .center
        label.horizontalAlignmentMode = .center
        label.zPosition = 1
        addChild(label)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Turns the arrow toward the target and sets the words beside it, on
    /// the side away from the arrow so they stay on screen.
    func point(angle: CGFloat, name: String, feetAhead: Double) {
        arrow.zRotation = angle
        let feet = max(0, Int((feetAhead / 10).rounded() * 10))
        let text = "\(name.prefix(1).uppercased())\(name.dropFirst()) \(feet.formatted()) ft"
        if text != shownText {
            shownText = text
            label.text = text
            let w = label.frame.width + 16
            plate.path = CGPath(roundedRect: CGRect(x: -w / 2, y: -13, width: w, height: 26),
                                cornerWidth: 13, cornerHeight: 13, transform: nil)
        }
        let w = label.frame.width + 16
        let offset = CGPoint(x: -cos(angle) * (w / 2 + 26), y: -sin(angle) * 34)
        label.position = offset
        plate.position = offset
    }
}
