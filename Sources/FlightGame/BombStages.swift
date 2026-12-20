import Foundation

/// The bomb run as a ladder of stages. Each adds one new thing to learn
/// on top of the last (SPEC: one new variable per level):
///
/// 1. Drop early: a big shed, from the usual cliff. The bomb keeps going
///    forward as it falls, so he has to let go before he's over it.
/// 2. High cliff: the same target from a cliff two thirds higher. A longer fall means
///    it carries farther, so he has to let go even earlier.
/// 3. Wind: a head- or tailwind, shown by windsocks. It changes how fast
///    the plane, and so the bomb, crosses the ground.
/// 4. Moving truck: the target drives off while the bomb falls, so he aims
///    where it will be, not where it is.
///
/// Stars on a stage unlock the next one.
public struct BombStage: Sendable, Equatable, Identifiable {
    public enum Target: Sendable, Equatable {
        /// The old shed, scaled up from its usual size.
        case shed(scale: Double)
        /// A truck driving away down the road, m/s.
        case truck(speed: Double)
    }

    public let number: Int
    public var id: Int { number }
    /// A couple of words, for the stage button.
    public let title: String
    /// What it teaches, as the planning screen says it.
    public let lesson: String
    /// Height of the cliff he throws from, metres.
    public let cliffHeight: Double
    /// Where the target stands (or where the truck starts), metres along the ground.
    public let targetStartX: Double
    public let target: Target
    /// Wind strength, m/s. Zero is still air; otherwise each throw gets it
    /// as a headwind or a tailwind, and the windsocks show which.
    public let windSpeed: Double
    /// Star rings, feet from the target's middle: three stars inside the first.
    public let ringFeet: [Double]

    public static let all: [BombStage] = [
        BombStage(number: 1, title: "Drop early",
                  lesson: "It keeps going forward as it falls: let go before you're over the shed",
                  cliffHeight: 30, targetStartX: DropTarget.x, target: .shed(scale: 1.25),
                  windSpeed: 0, ringFeet: [15, 35, 75]),
        BombStage(number: 2, title: "High cliff",
                  lesson: "Higher up, it falls for longer and goes farther: let go even earlier",
                  cliffHeight: 50, targetStartX: DropTarget.x, target: .shed(scale: 1),
                  windSpeed: 0, ringFeet: DropTarget.ringFeet),
        BombStage(number: 3, title: "Wind",
                  lesson: "Check the windsock: a tailwind carries it farther, a headwind holds it back",
                  cliffHeight: 50, targetStartX: DropTarget.x, target: .shed(scale: 1),
                  windSpeed: 4, ringFeet: DropTarget.ringFeet),
        BombStage(number: 4, title: "Moving truck",
                  lesson: "The truck drives on while it falls: drop where the truck will be",
                  cliffHeight: 50, targetStartX: Feet.toMetres(550), target: .truck(speed: 4),
                  windSpeed: 0, ringFeet: [8, 25, 60]),
    ]

    public static var count: Int { all.count }

    /// The stage with this number, clamped to the ones there are.
    public static func number(_ n: Int) -> BombStage {
        all[min(max(n, 1), all.count) - 1]
    }

    public var hasWind: Bool { windSpeed > 0 }

    /// How fast the target drives, m/s; zero for the shed.
    public var targetSpeed: Double {
        if case .truck(let speed) = target { return speed }
        return 0
    }

    public var isTruck: Bool { targetSpeed > 0 }

    /// What he's aiming at, in a word for the end card.
    public var targetName: String { isTruck ? "truck" : "shed" }

    // MARK: - The target's size and where it is

    /// The truck, metres: half its length and its height.
    public static let truckHalfLength = 2.4
    public static let truckHeight = 2.6

    /// How much bigger than the usual shed this one is; 1 for the truck.
    public var shedScale: Double {
        if case .shed(let scale) = target { return scale }
        return 1
    }

    /// Half the target's width along the ground, metres.
    public var halfWidth: Double {
        isTruck ? Self.truckHalfLength : DropTarget.shedHalfWidth * shedScale
    }

    /// The target's tallest point, metres.
    public var height: Double {
        isTruck ? Self.truckHeight : DropTarget.shedRidgeHeight * shedScale
    }

    /// The middle of the target, `time` seconds after the throw.
    public func targetX(at time: Double) -> Double {
        targetStartX + targetSpeed * max(time, 0)
    }

    /// Whether a point is inside the target at that moment: the shed's
    /// walls and roof, or the truck's box.
    public func contains(x px: Double, y py: Double, time: Double) -> Bool {
        let dx = abs(px - targetX(at: time))
        guard dx <= halfWidth, py >= 0 else { return false }
        if isTruck { return py <= Self.truckHeight }
        let s = shedScale
        let wall = DropTarget.shedWallHeight * s, ridge = DropTarget.shedRidgeHeight * s
        return py <= ridge - (ridge - wall) * dx / halfWidth
    }

    /// Stars for where the bomb went off, by the rings round the target
    /// where it was at that moment. Before any blast penalty.
    public func stars(impactX x: Double, time: Double) -> Int {
        let off = Feet.fromMetres(abs(x - targetX(at: time)))
        return ringFeet.filter { off <= $0 }.count
    }

    /// Where on its fall the bomb hits something: the first point inside
    /// the target, or the ground at the end. The fall starts `releaseTime`
    /// seconds after the throw, one point every `step` seconds.
    public func impactIndex(_ path: [PathPoint], releaseTime: Double, step: Double = Bomb.step) -> Int {
        path.indices.first { i in
            contains(x: path[i].x, y: path[i].y, time: releaseTime + Double(i) * step)
        } ?? max(path.count - 1, 0)
    }

    /// The wind for one throw: this stage's strength, blowing one way or the
    /// other. `tailwind` picks which.
    public func wind(tailwind: Bool) -> Double {
        hasWind ? (tailwind ? windSpeed : -windSpeed) : 0
    }
}

/// The bang can reach the plane. Let go low and it is still right above the
/// bomb when it goes off (both keep the same speed forward), so how high he
/// lets go is about how far the blast has to reach. The lesson: keep your
/// height.
public enum Blast {
    /// Closer than this, metres, the blast wrecks the plane: no stars.
    public static let wreckRadius = 3.0
    /// Closer than this it rattles the plane and costs a star.
    public static let rattleRadius = 6.0

    public enum Effect: Sendable, Equatable {
        case clear
        case rattled
        case wrecked
    }

    public static func effect(distance: Double) -> Effect {
        if distance < wreckRadius { return .wrecked }
        if distance < rattleRadius { return .rattled }
        return .clear
    }

    /// Stars once the blast has had its say.
    public static func stars(_ stars: Int, after effect: Effect) -> Int {
        switch effect {
        case .clear: return stars
        case .rattled: return max(0, stars - 1)
        case .wrecked: return 0
        }
    }

    /// The safe height, feet, to say on the end card.
    public static var safeFeet: Int { Int((Feet.fromMetres(rattleRadius) / 5).rounded() * 5) }
}

/// Best stars on each stage, kept on the device. Stage 1 is always open;
/// a star on a stage opens the next.
public struct StageProgress: Codable, Equatable, Sendable {
    /// Best stars by stage number.
    public private(set) var best: [Int: Int] = [:]

    public init() {}

    public func stars(for stage: Int) -> Int { best[stage] ?? 0 }

    public func isUnlocked(_ stage: Int) -> Bool {
        stage <= 1 || stars(for: stage - 1) > 0
    }

    /// The highest stage that's open.
    public var highestUnlocked: Int {
        (1...BombStage.count).last { isUnlocked($0) } ?? 1
    }

    public var totalStars: Int { best.values.reduce(0, +) }

    /// Records a run. Returns the stage this run opened, if it opened one.
    @discardableResult
    public mutating func record(stage: Int, stars: Int) -> Int? {
        let wasOpen = isUnlocked(stage + 1)
        best[stage] = max(self.stars(for: stage), stars)
        let next = stage + 1
        return !wasOpen && next <= BombStage.count && isUnlocked(next) ? next : nil
    }
}
