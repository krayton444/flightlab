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
    /// The distance tags on the red posts. They keep one size on screen, so
    /// the scene sets their scale to the camera's.
    private var postLabels: [TagNode] = []
    private var postLabelScale: CGFloat = 1
    /// Off in the planning view, where the posts are too small to see and
    /// the planning ruler has its own.
    var showsPostLabels = true {
        didSet { for tag in postLabels { tag.isHidden = !showsPostLabels } }
    }

    func setPostLabelScale(_ scale: CGFloat) {
        guard scale != postLabelScale else { return }
        postLabelScale = scale
        for tag in postLabels { tag.setScale(scale) }
    }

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
        postLabels.removeAll { $0.parent?.parent == nil }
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

        // A post every 25 ft, a tall red one every 100 ft with its distance
        // on it: a ruler laid along the ground, so distance is something he
        // can see as well as read.
        let step = Feet.toMetres(25)
        var k = Int((x0 / step).rounded(.up))
        while Double(k) * step < x0 + Self.chunkWidth {
            let x = Double(k) * step
            let major = k % 4 == 0
            let post = SKSpriteNode(
                color: major ? SKColor(red: 0.85, green: 0.20, blue: 0.15, alpha: 1) : SKColor(white: 0.97, alpha: 1),
                size: CGSize(width: Units.points(major ? 0.07 : 0.06), height: Units.points(major ? 1.6 : 0.8)))
            post.anchorPoint = CGPoint(x: 0.5, y: 0)
            post.position = Units.point(x: x, y: 0)
            post.zPosition = 2
            node.addChild(post)
            if major && k > 0 {
                let tag = TagNode(fontSize: 14)
                tag.text = "\((k * 25).formatted()) ft"
                tag.position = Units.point(x: x, y: 1.6)
                tag.zPosition = 2.5
                tag.isHidden = !showsPostLabels
                tag.setScale(postLabelScale)
                node.addChild(tag)
                postLabels.append(tag)
            }
            k += 1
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

        // Trees at true size, 5 to 10 m tall: something he knows the height
        // of, so the glider's height above them means something. None on or
        // under the cliff, and none in the yard round the house.
        let treeCount = Int(rng.next(in: 0...2.6))
        for _ in 0..<treeCount {
            let tx = x0 + rng.next(in: 2...(Self.chunkWidth - 2))
            let height = rng.next(in: 5...10)
            let width = rng.next(in: 0.45...0.7)
            guard tx > 6, !Self.landmarkClearance.contains(tx) else { continue }
            node.addChild(Self.tree(at: tx, height: height, width: width, rng: &rng))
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

    // MARK: - Things of a known size

    /// Ground kept clear of random trees, round the house and its own trees.
    static let landmarkClearance = 8.0 ... 40.0

    private static let trunkColour = SKColor(red: 0.42, green: 0.29, blue: 0.18, alpha: 1)
    private static let leafColour = SKColor(red: 0.19, green: 0.42, blue: 0.18, alpha: 1)

    /// A tree `height` metres tall; `width` is the crown's width as a
    /// fraction of its height.
    static func tree(at x: Double, height: Double, width: Double, rng: inout ChunkRandom) -> SKNode {
        let tree = SKNode()
        tree.position = Units.point(x: x, y: 0)
        tree.zPosition = -2
        let trunkHeight = height * 0.38
        let trunk = SKSpriteNode(color: trunkColour,
                                 size: CGSize(width: Units.points(max(0.25, height * 0.045)),
                                              height: Units.points(trunkHeight + 0.5)))
        trunk.anchorPoint = CGPoint(x: 0.5, y: 0)
        tree.addChild(trunk)
        let crownHeight = height - trunkHeight + 0.4
        let crownWidth = height * width
        for i in 0..<3 {
            let w = crownWidth * [1.0, 0.8, 0.62][i]
            let h = crownHeight * [0.62, 0.55, 0.45][i]
            let puff = SKShapeNode(ellipseOf: CGSize(width: Units.points(w), height: Units.points(h)))
            let shade = [1.0, 0.9, 1.1][i] * rng.next(in: 0.92...1.08)
            puff.fillColor = SKColor(red: 0.19 * shade, green: 0.42 * shade, blue: 0.18 * shade, alpha: 1)
            puff.strokeColor = .clear
            puff.position = Units.point(x: rng.next(in: -0.06...0.06) * crownWidth,
                                        y: trunkHeight + [0.28, 0.5, 0.7][i] * crownHeight)
            tree.addChild(puff)
        }
        return tree
    }

    /// A two-storey house and its trees a little way out from the cliff:
    /// the door is a person's height, the roof about 8 m up. The first
    /// thing below him when he launches that he knows the size of.
    static func makeLandmarks() -> SKNode {
        let node = SKNode()
        node.zPosition = -3
        let houseX = 20.0, wallWidth = 8.0, wallHeight = 5.6, ridge = 8.2

        let walls = SKSpriteNode(color: SKColor(red: 0.93, green: 0.88, blue: 0.78, alpha: 1),
                                 size: CGSize(width: Units.points(wallWidth), height: Units.points(wallHeight)))
        walls.anchorPoint = CGPoint(x: 0.5, y: 0)
        walls.position = Units.point(x: houseX, y: 0)
        node.addChild(walls)

        let roofPath = CGMutablePath()
        roofPath.addLines(between: [
            Units.point(x: houseX - wallWidth / 2 - 0.5, y: wallHeight),
            Units.point(x: houseX, y: ridge),
            Units.point(x: houseX + wallWidth / 2 + 0.5, y: wallHeight)
        ])
        roofPath.closeSubpath()
        let roof = SKShapeNode(path: roofPath)
        roof.fillColor = SKColor(red: 0.70, green: 0.25, blue: 0.18, alpha: 1)
        roof.strokeColor = SKColor(red: 0.50, green: 0.17, blue: 0.12, alpha: 1)
        roof.lineWidth = 3
        node.addChild(roof)

        let chimney = SKSpriteNode(color: SKColor(red: 0.55, green: 0.30, blue: 0.22, alpha: 1),
                                   size: CGSize(width: Units.points(0.7), height: Units.points(2.0)))
        chimney.anchorPoint = CGPoint(x: 0.5, y: 0)
        chimney.position = Units.point(x: houseX + 2.2, y: wallHeight + 0.9)
        chimney.zPosition = -0.1
        node.addChild(chimney)

        // Door 2.1 m: about a grown-up's height.
        let door = SKSpriteNode(color: SKColor(red: 0.36, green: 0.22, blue: 0.14, alpha: 1),
                                size: CGSize(width: Units.points(1.0), height: Units.points(2.1)))
        door.anchorPoint = CGPoint(x: 0.5, y: 0)
        door.position = Units.point(x: houseX - 1.4, y: 0)
        node.addChild(door)

        let glass = SKColor(red: 0.55, green: 0.75, blue: 0.92, alpha: 1)
        for (wx, wy) in [(houseX + 1.6, 0.9), (houseX - 2.6, 3.3), (houseX + 1.6, 3.3)] {
            let window = SKSpriteNode(color: glass, size: CGSize(width: Units.points(1.2), height: Units.points(1.2)))
            window.anchorPoint = CGPoint(x: 0.5, y: 0)
            window.position = Units.point(x: wx, y: wy)
            node.addChild(window)
        }

        var rng = ChunkRandom(seed: 0x5EED_0F_70A5)
        for (tx, th) in [(11.5, 6.5), (29.0, 9.0), (33.5, 7.0)] {
            node.addChild(tree(at: tx, height: th, width: 0.55, rng: &rng))
        }
        return node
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
