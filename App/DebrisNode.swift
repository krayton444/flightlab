import SpriteKit

/// The glider coming apart when it hits the ground hard: the body, the wing,
/// the tail and a couple of splinters tumble off as separate pieces.
///
/// Visual only. The flight model ends at touchdown and knows nothing about
/// this. Each piece's motion is worked out once at the moment of impact, as a
/// table of poses against time since impact, so the live crash and the replay
/// (played, paused or scrubbed back and forth) always show the same thing.
@MainActor
final class DebrisNode: SKNode {
    /// Vertical speed into the ground, m/s, at or above which the glider
    /// breaks up. The gentle scripted glide touches down at about 1.8 m/s and
    /// the nose-down push hits at about 7.2 m/s (Python reference). A crash
    /// between 2.5 m/s (the landed/crashed line in `FlightScene.touchDown`)
    /// and this is a hard landing: dust, but the glider stays in one piece.
    static let breakupSinkRate = 4.0
    /// How long after impact the pieces are simulated, and how much of it the
    /// replay shows. They are at rest well before the end.
    static let duration = 1.8
    static let step = 1.0 / 120.0

    /// The glider's motion at the moment it hit, world frame, SI.
    struct Impact {
        var x: Double
        var vx: Double
        var vy: Double
        var pitch: Double
        var pitchRate: Double
    }

    /// One part to throw, cut from the aircraft drawing.
    struct Part {
        /// Drawing, already positioned so its own centre is at the origin.
        var node: SKNode
        /// Centre of the part in body frame, metres from the CG.
        var centreX: Double
        var centreY: Double
        /// Half its length and half its height, metres, for ground contact.
        var halfLength: Double
        var halfHeight: Double
        /// Extra kick on top of the glider's own motion, as fractions of the
        /// impact sink rate, and an extra spin in rad/s.
        var kickX: Double
        var kickY: Double
        var spin: Double
    }

    private struct Pose {
        var x: Double
        var y: Double
        var angle: Double
    }

    private var pieces: [(node: SKNode, poses: [Pose])] = []
    /// Each time a piece hits the grass hard: when, where, and how hard.
    private var hits: [(time: Double, x: Double, speed: Double)] = []
    /// The last time shown, so a hit puffs dust once as time passes it.
    private var shownTime = 0.0
    /// The piece the camera follows: the body, which carries the most.
    private var focusIndex = 0

    var hasPieces: Bool { !pieces.isEmpty }

    /// Builds the pieces and works out where each one goes.
    func breakApart(_ parts: [Part], impact: Impact) {
        clear()
        let sink = max(-impact.vy, 0)
        let severity = min(2, max(1, sink / Self.breakupSinkRate))
        let c = cos(impact.pitch)
        let s = sin(impact.pitch)
        for part in parts {
            // Where the part is in the world, and how fast that point was
            // moving along the ground: the glider's velocity plus its pitch
            // rotation.
            let rx = part.centreX * c - part.centreY * s
            let ry = part.centreX * s + part.centreY * c
            let pointVX = impact.vx - impact.pitchRate * ry
            // The nose digs in, so most of the forward speed goes into
            // breaking things; the parts rebound a little and get flung up.
            let start = Body(
                x: impact.x + rx,
                y: max(ry, 0),
                vx: 0.3 * pointVX + part.kickX * sink,
                vy: 0.15 * sink + part.kickY * sink,
                angle: impact.pitch,
                spin: impact.pitchRate + part.spin * severity * 0.5,
                halfLength: part.halfLength,
                halfHeight: part.halfHeight)
            let (poses, pieceHits) = Self.trajectory(from: start)
            hits += pieceHits
            addChild(part.node)
            pieces.append((node: part.node, poses: poses))
        }
        focusIndex = 0
        shownTime = 0
        show(at: 0)
    }

    func clear() {
        removeAllChildren()
        pieces.removeAll()
        hits.removeAll()
        shownTime = 0
    }

    /// Puts every piece where it is `time` seconds after the impact.
    func show(at time: Double) {
        for piece in pieces {
            let pose = Self.pose(piece.poses, at: time)
            piece.node.position = Units.point(x: pose.x, y: pose.y)
            piece.node.zRotation = CGFloat(pose.angle)
        }
        // Dust where a piece lands, as time runs forward past the hit
        // (live, or the replay playing or scrubbed forward).
        if time > shownTime {
            for hit in hits where hit.time > shownTime && hit.time <= time {
                puffDust(x: hit.x, speed: hit.speed)
            }
        }
        shownTime = time
    }

    private func puffDust(x: Double, speed: Double) {
        let size = min(1.6, 0.6 + speed / 4)
        for i in 0..<3 {
            let puff = SKShapeNode(circleOfRadius: Units.points(0.04 * size))
            puff.fillColor = SKColor(red: 0.62, green: 0.52, blue: 0.38, alpha: 0.7)
            puff.strokeColor = .clear
            puff.position = Units.point(x: x + 0.05 * Double(i - 1), y: 0.02)
            puff.zPosition = 1
            addChild(puff)
            let drift = CGVector(dx: Units.points(0.12 * Double(i - 1)), dy: Units.points(0.10 + 0.04 * Double(i)))
            puff.run(.sequence([
                .group([.move(by: drift, duration: 0.7), .scale(to: 2.4, duration: 0.7),
                        .fadeOut(withDuration: 0.7)]),
                .removeFromParent()
            ]))
        }
    }

    /// Where the camera should look, `time` seconds after the impact.
    func focus(at time: Double) -> CGPoint? {
        guard pieces.indices.contains(focusIndex) else { return nil }
        let pose = Self.pose(pieces[focusIndex].poses, at: time)
        return Units.point(x: pose.x, y: max(pose.y, 0))
    }

    private static func pose(_ poses: [Pose], at time: Double) -> Pose {
        let i = Int((max(time, 0) / step).rounded())
        return poses[min(i, poses.count - 1)]
    }

    // MARK: - Motion

    private struct Body {
        var x, y, vx, vy, angle, spin: Double
        var halfLength, halfHeight: Double

        /// How far below its centre the piece reaches at its current angle.
        var reachBelow: Double {
            halfLength * abs(sin(angle)) + halfHeight * abs(cos(angle))
        }
    }

    /// Gravity, a soft bounce off the grass, sliding friction, and a pull
    /// towards lying flat once a piece is on the ground. Simple, but every
    /// piece comes to rest inside `duration`.
    private static func trajectory(from start: Body) -> ([Pose], [(time: Double, x: Double, speed: Double)]) {
        let g = 9.81
        let friction = 9.0          // m/s², sliding on grass
        let restitution = 0.3
        var b = start
        var poses: [Pose] = [Pose(x: b.x, y: max(b.y, b.reachBelow), angle: b.angle)]
        let steps = Int(duration / step)
        poses.reserveCapacity(steps + 1)
        var hits: [(time: Double, x: Double, speed: Double)] = []
        for n in 0..<steps {
            b.vy -= g * step
            b.x += b.vx * step
            b.y += b.vy * step
            b.angle += b.spin * step
            let reach = b.reachBelow
            if b.y < reach {
                b.y = reach
                if b.vy < 0 {
                    if b.vy < -1.2 { hits.append((Double(n + 1) * step, b.x, -b.vy)) }
                    b.vy = -b.vy * restitution
                    if b.vy < 0.5 { b.vy = 0 }
                    b.spin *= 0.5
                }
                let dv = friction * step
                b.vx = abs(b.vx) <= dv ? 0 : b.vx - (b.vx > 0 ? dv : -dv)
                // Tip over onto a flat side and stop rocking.
                b.spin += (-40 * sin(2 * b.angle) - 8 * b.spin) * step
            }
            poses.append(Pose(x: b.x, y: b.y, angle: b.angle))
        }
        return (poses, hits)
    }
}
