import SpriteKit
import UIKit

/// Day, or a sunset with an orange sky, a low sun and purple hills.
enum TimeOfDay: Sendable {
    case day, sunset

    /// The haze the far hills fade into: the colour of the sky at the horizon.
    var haze: UIColor {
        switch self {
        case .day: return UIColor(red: 0.84, green: 0.91, blue: 0.97, alpha: 1)
        case .sunset: return UIColor(red: 1.00, green: 0.74, blue: 0.52, alpha: 1)
        }
    }
}

/// The far distance, drawn in screen space behind the world: a sun, three
/// ranges of hills on the horizon and a few big slow clouds. Each range moves
/// more slowly than the one in front of it, and the further ones fade into
/// the haze, so they read as far away. Decoration only; nothing here is to
/// scale, so heights are still read against the trees, the house and the
/// posts.
@MainActor
final class BackdropNode: SKNode {
    /// One stretch of hills, drawn once and laid end to end.
    private struct Range {
        let tiles: [SKSpriteNode]
        let width: CGFloat
        let height: CGFloat
        /// Screen points moved per world point the camera moves.
        let parallax: CGFloat
    }

    private var ranges: [Range] = []
    private let sun = SKNode()
    private var clouds: [(node: SKNode, baseX: CGFloat, heightFraction: CGFloat, parallax: CGFloat)] = []
    /// Haze over the far ranges, thickest at the horizon.
    private let haze = SKSpriteNode()
    private(set) var timeOfDay: TimeOfDay = .day

    override init() {
        super.init()
        build()
    }

    /// Redraws the hills, sun and clouds for a time of day.
    func apply(_ time: TimeOfDay) {
        guard time != timeOfDay else { return }
        timeOfDay = time
        removeAllChildren()
        sun.removeAllChildren()
        ranges.removeAll()
        clouds.removeAll()
        build()
    }

    private func build() {
        let sunset = timeOfDay == .sunset
        let hazeColour = timeOfDay.haze
        // Further ranges are paler, more of the haze's colour, and slower.
        let far = makeRange(width: 900, height: 125, seed: 3, parallax: 0.012,
                            colour: (sunset ? UIColor(red: 0.50, green: 0.36, blue: 0.56, alpha: 1)
                                            : UIColor(red: 0.56, green: 0.70, blue: 0.80, alpha: 1))
                                .mixed(with: hazeColour, amount: 0.35), z: 0)
        let middle = makeRange(width: 780, height: 100, seed: 7, parallax: 0.024,
                               colour: (sunset ? UIColor(red: 0.42, green: 0.32, blue: 0.46, alpha: 1)
                                               : UIColor(red: 0.50, green: 0.66, blue: 0.62, alpha: 1))
                                   .mixed(with: hazeColour, amount: 0.18), z: 1)
        let near = makeRange(width: 700, height: 80, seed: 11, parallax: 0.04,
                             colour: sunset ? UIColor(red: 0.36, green: 0.40, blue: 0.30, alpha: 1)
                                            : UIColor(red: 0.50, green: 0.68, blue: 0.48, alpha: 1), z: 2)
        ranges = [far, middle, near]
        haze.texture = SKTexture(image: Self.hazeImage(colour: hazeColour))
        haze.anchorPoint = CGPoint(x: 0.5, y: 0)
        haze.zPosition = 1.5
        addChild(haze)
        buildSun()
        buildClouds()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// `cameraX` in world points; `groundY` is where the ground line sits on
    /// screen, from the centre, in screen points.
    func update(cameraX: CGFloat, groundY: CGFloat, zoom: CGFloat, size: CGSize) {
        guard size.width > 0 else { return }
        // Further out, the hills sit a little lower and smaller, as they
        // would from higher up.
        let shrink = max(0.6, min(1, 1 / pow(max(zoom, 0.01), 0.35)))
        for range in ranges {
            let shift = (cameraX * range.parallax).truncatingRemainder(dividingBy: range.width)
            let first = -size.width / 2 - shift - range.width
            for (i, tile) in range.tiles.enumerated() {
                tile.position = CGPoint(x: first + CGFloat(i) * range.width, y: groundY - 2)
                tile.yScale = shrink
            }
        }
        haze.size = CGSize(width: size.width + 4, height: 130 * shrink)
        haze.position = CGPoint(x: 0, y: groundY - 2)
        // Left of the pitch gauge and below the distance readout, so it
        // never sits behind either.
        // At sunset it sits low, half behind the far hills.
        sun.position = timeOfDay == .sunset
            ? CGPoint(x: size.width * 0.18, y: groundY + 70)
            : CGPoint(x: size.width * 0.14, y: size.height * 0.24)
        for cloud in clouds {
            let span = size.width + 400
            var x = (cloud.baseX - cameraX * cloud.parallax).truncatingRemainder(dividingBy: span)
            if x < 0 { x += span }
            // Low over the far hills, so they drop away below as the glider
            // climbs, like the hills, and stay out from behind the meters.
            cloud.node.position = CGPoint(x: x - span / 2, y: groundY + 60 + 500 * cloud.heightFraction)
        }
    }

    // MARK: - Drawing

    private func makeRange(width: CGFloat, height: CGFloat, seed: Int, parallax: CGFloat,
                           colour: UIColor, z: CGFloat) -> Range {
        let texture = SKTexture(image: Self.hillImage(width: width, height: height, seed: seed, colour: colour))
        // Enough copies to cover the widest screen with one to spare on
        // each side.
        var tiles: [SKSpriteNode] = []
        for _ in 0..<5 {
            let tile = SKSpriteNode(texture: texture, size: CGSize(width: width + 1, height: height))
            tile.anchorPoint = CGPoint(x: 0, y: 0)
            tile.zPosition = z
            addChild(tile)
            tiles.append(tile)
        }
        return Range(tiles: tiles, width: width, height: height, parallax: parallax)
    }

    /// A row of rounded hills that joins up with itself end to end: the
    /// outline is a sum of sine waves that each fit a whole number of times
    /// across the width.
    private static func hillImage(width: CGFloat, height: CGFloat, seed: Int, colour: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        let waves: [(cycles: Double, amount: Double, phase: Double)] = [
            (2, 0.30, Double(seed) * 0.7),
            (3, 0.18, Double(seed) * 1.9),
            (5, 0.10, Double(seed) * 2.3),
            (9, 0.04, Double(seed) * 0.4)
        ]
        return renderer.image { ctx in
            let path = UIBezierPath()
            path.move(to: CGPoint(x: 0, y: height))
            let steps = 120
            for i in 0...steps {
                let u = Double(i) / Double(steps)
                var h = 0.45
                for w in waves { h += w.amount * sin(2 * .pi * w.cycles * u + w.phase) }
                let y = height * CGFloat(1 - min(0.98, max(0.08, h)))
                path.addLine(to: CGPoint(x: width * CGFloat(u), y: y))
            }
            path.addLine(to: CGPoint(x: width, y: height))
            path.close()
            colour.setFill()
            path.fill()
            // A soft lighter rim along the tops, where the sun catches them.
            ctx.cgContext.saveGState()
            path.addClip()
            UIColor(white: 1, alpha: 0.12).setStroke()
            path.lineWidth = 6
            path.stroke()
            ctx.cgContext.restoreGState()
        }
    }

    private func buildSun() {
        let sunset = timeOfDay == .sunset
        let glowColour = sunset ? SKColor(red: 1, green: 0.62, blue: 0.30, alpha: 1)
                                : SKColor(red: 1, green: 0.95, blue: 0.75, alpha: 1)
        for (radius, alpha) in [(70.0, 0.10), (48.0, 0.18), (32.0, 0.35)] {
            let glow = SKShapeNode(circleOfRadius: radius * (sunset ? 1.3 : 1))
            glow.fillColor = glowColour.withAlphaComponent(alpha)
            glow.strokeColor = .clear
            sun.addChild(glow)
        }
        let disc = SKShapeNode(circleOfRadius: sunset ? 30 : 22)
        disc.fillColor = sunset ? SKColor(red: 1, green: 0.55, blue: 0.28, alpha: 1)
                                : SKColor(red: 1, green: 0.96, blue: 0.80, alpha: 1)
        disc.strokeColor = .clear
        sun.addChild(disc)
        sun.zPosition = -1
        addChild(sun)
    }

    /// Soft clouds far off, drifting by slowly. The small clouds that
    /// slide past at the glider's own speed are in the world, in
    /// `SceneryNode`.
    private func buildClouds() {
        let specs: [(x: CGFloat, h: CGFloat, w: CGFloat, parallax: CGFloat)] = [
            (60, 0.22, 150, 0.06), (520, 0.12, 200, 0.05), (900, 0.30, 130, 0.07), (1300, 0.17, 180, 0.055)
        ]
        for spec in specs {
            let cloud = SKNode()
            let puffs: [(dx: CGFloat, dy: CGFloat, r: CGFloat)] = [
                (-0.32, -0.02, 0.22), (-0.10, 0.08, 0.30), (0.14, 0.04, 0.26), (0.34, -0.03, 0.18), (0, -0.06, 0.24)
            ]
            for p in puffs {
                let puff = SKShapeNode(ellipseOf: CGSize(width: spec.w * p.r * 2, height: spec.w * p.r * 1.3))
                puff.position = CGPoint(x: spec.w * p.dx, y: spec.w * p.dy)
                // Faint, so the meters drawn over them stay easy to read.
                puff.fillColor = timeOfDay == .sunset ? SKColor(red: 1, green: 0.80, blue: 0.76, alpha: 0.35)
                                                      : SKColor(white: 1, alpha: 0.30)
                puff.strokeColor = .clear
                cloud.addChild(puff)
            }
            cloud.zPosition = 0.5
            addChild(cloud)
            clouds.append((node: cloud, baseX: spec.x, heightFraction: spec.h, parallax: spec.parallax))
        }
    }

    /// A strip of the haze colour, solid at the bottom and clear at the top.
    private static func hazeImage(colour: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 64), format: format)
        return renderer.image { ctx in
            let colors = [colour.withAlphaComponent(0).cgColor,
                          colour.withAlphaComponent(0.30).cgColor,
                          colour.withAlphaComponent(0.55).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
                                      locations: [0, 0.6, 1])!
            ctx.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 64), options: [])
        }
    }
}
