import SpriteKit

/// Ground, distance posts and clouds, generated in chunks as the camera moves.
/// Everything is at true world scale so the motion on screen is the motion of
/// the aircraft: clouds slide past at its real speed and the ground comes up
/// at its real sink rate.
@MainActor
final class SceneryNode: SKNode {
    static let chunkWidth = 40.0   // m
    static let groundColour = SKColor(red: 0.42, green: 0.66, blue: 0.30, alpha: 1)

    private var chunks: [Int: SKNode] = [:]

    func update(visibleFrom minX: Double, to maxX: Double) {
        let first = Int((minX / Self.chunkWidth).rounded(.down)) - 1
        let last = Int((maxX / Self.chunkWidth).rounded(.down)) + 1
        for i in first...last where chunks[i] == nil {
            let chunk = makeChunk(i)
            addChild(chunk)
            chunks[i] = chunk
        }
        for (i, chunk) in chunks where i < first || i > last {
            chunk.removeFromParent()
            chunks[i] = nil
        }
    }

    private func makeChunk(_ index: Int) -> SKNode {
        var rng = ChunkRandom(seed: UInt64(bitPattern: Int64(index)) &* 0x9E37_79B9_7F4A_7C15 &+ 1)
        let node = SKNode()
        let x0 = Double(index) * Self.chunkWidth

        let ground = SKSpriteNode(color: Self.groundColour,
                                  size: CGSize(width: Units.points(Self.chunkWidth) + 1, height: Units.points(40)))
        ground.anchorPoint = CGPoint(x: 0, y: 1)
        ground.position = Units.point(x: x0, y: 0)
        ground.zPosition = 0
        node.addChild(ground)

        let grass = SKSpriteNode(color: SKColor(red: 0.30, green: 0.52, blue: 0.22, alpha: 1),
                                 size: CGSize(width: Units.points(Self.chunkWidth) + 1, height: 5))
        grass.anchorPoint = CGPoint(x: 0, y: 1)
        grass.position = Units.point(x: x0, y: 0)
        grass.zPosition = 1
        node.addChild(grass)

        // A post every 10 m, a tall red one every 50 m: a ruler laid along the
        // ground, so distance is something he can see rather than read.
        var x = (x0 / 10).rounded(.up) * 10
        while x < x0 + Self.chunkWidth {
            let major = Int(x) % 50 == 0
            let post = SKSpriteNode(
                color: major ? SKColor(red: 0.85, green: 0.20, blue: 0.15, alpha: 1) : SKColor(white: 0.97, alpha: 1),
                size: CGSize(width: Units.points(major ? 0.10 : 0.06), height: Units.points(major ? 1.6 : 0.8)))
            post.anchorPoint = CGPoint(x: 0.5, y: 0)
            post.position = Units.point(x: x, y: 0)
            post.zPosition = 2
            node.addChild(post)
            x += 10
        }

        for _ in 0..<3 {
            let bx = x0 + rng.next(in: 0...Self.chunkWidth)
            let bush = SKShapeNode(ellipseOf: CGSize(width: Units.points(rng.next(in: 0.6...1.6)),
                                                     height: Units.points(rng.next(in: 0.4...0.8))))
            bush.fillColor = SKColor(red: 0.24, green: 0.45, blue: 0.20, alpha: 1)
            bush.strokeColor = .clear
            bush.position = Units.point(x: bx, y: 0.1)
            bush.zPosition = 1.5
            node.addChild(bush)
        }

        // Enough clouds that one is nearly always on screen: high up, they
        // are the only thing that shows the glider is moving.
        for _ in 0..<7 {
            let cx = x0 + rng.next(in: 0...Self.chunkWidth)
            let cy = rng.next(in: 3...45)
            node.addChild(cloud(at: Units.point(x: cx, y: cy), size: rng.next(in: 1.2...3.2), rng: &rng))
        }
        return node
    }

    private func cloud(at centre: CGPoint, size: Double, rng: inout ChunkRandom) -> SKNode {
        let cloud = SKNode()
        cloud.position = centre
        cloud.zPosition = -1
        for i in 0..<4 {
            let w = Units.points(size * rng.next(in: 0.5...0.9))
            let puff = SKShapeNode(ellipseOf: CGSize(width: w, height: w * 0.6))
            puff.fillColor = SKColor(white: 1, alpha: 0.82)
            puff.strokeColor = .clear
            puff.position = CGPoint(x: CGFloat(i - 2) * Units.points(size * 0.28),
                                    y: CGFloat(rng.next(in: -0.15...0.2)) * Units.points(size))
            cloud.addChild(puff)
        }
        return cloud
    }

    /// The launch cliff. Its lip is just behind the tail at launch.
    static func makeCliff(top: Double) -> SKNode {
        let lip = -0.9
        let points: [(Double, Double)] = [
            (-90, -2), (-90, top - 0.15), (lip - 0.4, top - 0.15), (lip, top - 0.35),
            (lip + 1.2, top - 6), (lip + 2.0, top - 14), (lip + 3.0, top - 24), (lip + 4.0, -2)
        ]
        let path = CGMutablePath()
        path.addLines(between: points.map { Units.point(x: $0.0, y: $0.1) })
        path.closeSubpath()
        let rock = SKShapeNode(path: path)
        rock.fillColor = SKColor(red: 0.58, green: 0.47, blue: 0.36, alpha: 1)
        rock.strokeColor = SKColor(red: 0.40, green: 0.32, blue: 0.24, alpha: 1)
        rock.lineWidth = 2
        rock.zPosition = -4

        let turf = SKSpriteNode(color: SKColor(red: 0.30, green: 0.52, blue: 0.22, alpha: 1),
                                size: CGSize(width: Units.points(lip - 0.4 + 90), height: 8))
        turf.anchorPoint = CGPoint(x: 1, y: 1)
        turf.position = Units.point(x: lip - 0.4, y: top - 0.15)
        turf.position.y += 4
        rock.addChild(turf)
        return rock
    }
}

/// Small deterministic generator so each chunk looks the same every visit.
struct ChunkRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed == 0 ? 0x2545_F491_4F6C_DD1D : seed }

    mutating func nextUInt() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }

    mutating func next(in range: ClosedRange<Double>) -> Double {
        let unit = Double(nextUInt() >> 11) / Double(1 << 53)
        return range.lowerBound + unit * (range.upperBound - range.lowerBound)
    }
}
