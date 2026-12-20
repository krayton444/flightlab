import SpriteKit

/// The bomb going off: a white flash, a fireball, a ring of dust racing
/// out along the grass, clods of earth thrown up, smoke rolling upward and a
/// scorched crater left behind. Cartoon, not gory: there is nobody there.
///
/// Like `DebrisNode`, everything is worked out from the time since the bang,
/// with no running actions, so the live explosion and the replay (played,
/// paused or scrubbed back and forth) always show the same thing.
@MainActor
final class ExplosionNode: SKNode {
    /// How long it runs, seconds, and how much of it the replay shows.
    static let duration = 2.6

    private let crater = SKShapeNode(ellipseOf: CGSize(width: Units.points(2.4), height: Units.points(0.26)))
    private let flash = SKShapeNode(circleOfRadius: Units.points(1))
    private let ring = SKShapeNode(ellipseOf: CGSize(width: Units.points(2), height: Units.points(0.5)))
    private var fireballs: [(node: SKShapeNode, dx: Double, dy: Double, radius: Double, delay: Double)] = []
    private var smoke: [(node: SKShapeNode, dx: Double, rise: Double, radius: Double, delay: Double)] = []
    private var clods: [(node: SKShapeNode, vx: Double, vy: Double, spin: Double)] = []
    private let word = SKNode()
    /// Where it went off, metres along the ground, and how high: on the
    /// grass, or on the shed's roof or wall.
    private(set) var groundX = 0.0
    private(set) var height = 0.0

    override init() {
        super.init()
        isHidden = true
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// The same scatter every time for the same index, so the replay matches.
    private static func jitter(_ i: Int, _ salt: Double) -> Double {
        let v = sin(Double(i) * 12.9898 + salt * 78.233) * 43758.5453
        return v - v.rounded(.down)   // 0 ..< 1
    }

    /// Builds the explosion at `x` metres along the ground, `y` up.
    func build(atX x: Double, y: Double = 0) {
        clear()
        groundX = x
        height = y
        position = Units.point(x: x, y: 0)

        crater.fillColor = SKColor(red: 0.20, green: 0.15, blue: 0.11, alpha: 0.9)
        crater.strokeColor = SKColor(red: 0.12, green: 0.09, blue: 0.07, alpha: 0.9)
        crater.lineWidth = 2
        crater.position = CGPoint(x: 0, y: Units.points(0.02))
        crater.zPosition = 0
        addChild(crater)

        ring.fillColor = .clear
        ring.strokeColor = SKColor(red: 0.85, green: 0.75, blue: 0.55, alpha: 1)
        ring.lineWidth = 6
        ring.position = CGPoint(x: 0, y: Units.points(0.05))
        ring.zPosition = 1
        addChild(ring)

        for i in 0..<16 {
            let clod = SKShapeNode(rectOf: CGSize(width: Units.points(0.10 + 0.08 * Self.jitter(i, 1)),
                                                  height: Units.points(0.07 + 0.05 * Self.jitter(i, 2))),
                                   cornerRadius: Units.points(0.02))
            clod.fillColor = SKColor(red: 0.40 + 0.12 * Self.jitter(i, 3), green: 0.30, blue: 0.19, alpha: 1)
            clod.strokeColor = SKColor(red: 0.22, green: 0.16, blue: 0.10, alpha: 1)
            clod.lineWidth = 1
            clod.zPosition = 2
            addChild(clod)
            let side = i % 2 == 0 ? 1.0 : -1.0
            clods.append((clod, vx: side * (1.0 + 4.5 * Self.jitter(i, 4)),
                          vy: 4.5 + 5.5 * Self.jitter(i, 5), spin: side * (4 + 8 * Self.jitter(i, 6))))
        }

        for i in 0..<9 {
            let puff = SKShapeNode(circleOfRadius: Units.points(1))
            puff.strokeColor = .clear
            puff.zPosition = 3
            addChild(puff)
            smoke.append((puff, dx: (Self.jitter(i, 7) - 0.5) * 3.4, rise: 1.2 + 1.2 * Self.jitter(i, 8),
                          radius: 1.0 + 0.8 * Self.jitter(i, 9), delay: 0.18 + 0.05 * Double(i)))
        }

        for i in 0..<8 {
            let ball = SKShapeNode(circleOfRadius: Units.points(1))
            ball.lineWidth = 4
            ball.zPosition = 4
            addChild(ball)
            let angle = Double(i) / 8 * .pi
            fireballs.append((ball, dx: cos(angle) * (0.8 + 0.8 * Self.jitter(i, 10)),
                              dy: 0.7 + sin(angle) * (1.0 + 0.7 * Self.jitter(i, 11)),
                              radius: 0.8 + 0.7 * Self.jitter(i, 12), delay: 0.02 * Double(i % 4)))
        }
        // The heart of it, on top.
        let core = SKShapeNode(circleOfRadius: Units.points(1))
        core.strokeColor = .clear
        core.zPosition = 5
        addChild(core)
        fireballs.append((core, dx: 0, dy: 1.0, radius: 1.5, delay: 0))

        flash.fillColor = SKColor(red: 1, green: 1, blue: 0.85, alpha: 1)
        flash.strokeColor = .clear
        flash.position = CGPoint(x: 0, y: Units.points(0.7 + y))
        flash.zPosition = 6
        addChild(flash)

        // A comic-book word over the top.
        let back = SKLabelNode(text: "BOOM!")
        back.fontName = "AvenirNext-Heavy"
        back.fontSize = 110
        back.fontColor = SKColor(red: 0.75, green: 0.10, blue: 0.05, alpha: 1)
        back.position = CGPoint(x: 6, y: -6)
        let front = SKLabelNode(text: "BOOM!")
        front.fontName = "AvenirNext-Heavy"
        front.fontSize = 110
        front.fontColor = SKColor(red: 1.0, green: 0.88, blue: 0.20, alpha: 1)
        word.addChild(back)
        word.addChild(front)
        word.position = CGPoint(x: 0, y: Units.points(3.4 + y))
        word.zPosition = 7
        addChild(word)
        isHidden = false
        show(at: 0)
    }

    func clear() {
        removeAllChildren()
        fireballs.removeAll()
        smoke.removeAll()
        clods.removeAll()
        word.removeAllChildren()
        isHidden = true
    }

    /// Where the camera should look: the middle of the fireball.
    var focus: CGPoint { CGPoint(x: position.x, y: Units.points(1.2 + height)) }

    private static func ease(_ x: Double) -> Double {
        let t = min(1, max(0, x))
        return 1 - (1 - t) * (1 - t)
    }

    /// Fire colour by age: white-yellow, bright orange, then deep red.
    private static func fire(_ age: Double, hot: Bool) -> SKColor {
        let t = min(1, max(0, age / (hot ? 1.2 : 0.8)))
        return SKColor(red: 1.0, green: 0.96 - 0.68 * t, blue: 0.40 - 0.36 * t, alpha: 1)
    }

    /// Shows the explosion `time` seconds after the bang.
    func show(at time: Double) {
        let t = max(time, 0)

        crater.alpha = t > 0.03 ? 1 : 0

        let f = Self.ease(t / 0.08)
        flash.setScale(CGFloat(0.3 + 3.2 * f))
        flash.alpha = CGFloat(max(0, 1 - t / 0.25))

        ring.setScale(CGFloat(0.2 + 6 * Self.ease(t / 0.55)))
        ring.alpha = CGFloat(max(0, 0.9 - t / 0.6))

        for ball in fireballs {
            let age = t - ball.delay
            guard age > 0 else { ball.node.alpha = 0; continue }
            let grow = Self.ease(age / 0.22) * (1 + 0.35 * age)
            ball.node.setScale(CGFloat(Units.points(ball.radius * grow) / Units.points(1)))
            ball.node.position = Units.point(x: ball.dx * (0.4 + 0.6 * Self.ease(age / 0.3)),
                                             y: height + ball.dy + 0.9 * age)
            let hot = ball.radius >= 1.5
            ball.node.fillColor = Self.fire(age, hot: hot)
            ball.node.strokeColor = SKColor(red: 0.85, green: 0.30, blue: 0.05, alpha: hot ? 0 : 1)
            ball.node.alpha = CGFloat(age < 0.45 ? 1 : max(0, 1 - (age - 0.45) / 0.5))
        }

        for puff in smoke {
            let age = t - puff.delay
            guard age > 0 else { puff.node.alpha = 0; continue }
            let grow = 0.4 + 1.1 * Self.ease(age / 1.4)
            puff.node.setScale(CGFloat(puff.radius * grow))
            puff.node.position = Units.point(x: puff.dx * (0.5 + 0.4 * age), y: height + 0.6 + puff.rise * age)
            let grey = 0.35 + 0.12 * min(age, 1)
            puff.node.fillColor = SKColor(white: grey, alpha: 1)
            puff.node.alpha = CGFloat(min(0.85, age / 0.2 * 0.85) * max(0, 1 - age / 2.4))
        }

        let g = 9.81
        for clod in clods {
            // Up and out, then lying where it lands.
            // From its start height back down to the grass.
            let h0 = 0.2 + height
            let land = (clod.vy + (clod.vy * clod.vy + 2 * g * h0).squareRoot()) / g
            let tt = min(t, land)
            let x = clod.vx * tt
            let y = max(0.03, 0.2 + height + clod.vy * tt - 0.5 * g * tt * tt)
            clod.node.position = Units.point(x: x, y: y)
            clod.node.zRotation = CGFloat(clod.spin * tt)
            clod.node.alpha = t < 0.04 ? 0 : 1
        }

        let pop = t < 0.12 ? 0 : (t < 0.32 ? 1.25 * Self.ease((t - 0.12) / 0.2) : 1.25 - 0.25 * Self.ease((t - 0.32) / 0.2))
        word.setScale(CGFloat(pop))
        word.alpha = CGFloat(t < 1.4 ? 1 : max(0, 1 - (t - 1.4) / 0.4))
    }
}
