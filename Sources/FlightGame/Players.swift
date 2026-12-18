import Foundation

// Players and ghosts: one to four players taking turns on one device, each
// player's best flight kept as a ghost for the others to race. Pure game
// rules, no UI, so they run under `swift test` like the prediction rules.

/// One moment of a recorded flight, enough to draw a ghost glider: when,
/// where (world metres from the cliff edge, height above the ground) and
/// its pitch in radians.
public struct GhostSample: Codable, Sendable, Equatable {
    public var t: Double
    public var x: Double
    public var y: Double
    public var pitch: Double

    public init(t: Double, x: Double, y: Double, pitch: Double) {
        self.t = t
        self.x = x
        self.y = y
        self.pitch = pitch
    }
}

/// A whole flight, kept so it can be flown again as a ghost.
public struct GhostRun: Codable, Sendable, Equatable {
    /// In time order, from the throw to touchdown.
    public let samples: [GhostSample]
    /// How far along the ground it got, in metres. This is the score.
    public let distance: Double

    public init(samples: [GhostSample], distance: Double) {
        self.samples = samples
        self.distance = max(0, distance)
    }

    /// Seconds from the throw to the last sample.
    public var duration: Double { samples.last?.t ?? 0 }

    /// Where the ghost is `t` seconds after its throw, in between samples
    /// by straight lines. Before the first sample it waits at the start;
    /// after the last it stays where it came down.
    public func pose(at t: Double) -> GhostSample? {
        guard let first = samples.first, let last = samples.last else { return nil }
        if t <= first.t { return first }
        if t >= last.t { return last }
        // Binary search for the pair either side of t.
        var lo = 0, hi = samples.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if samples[mid].t <= t { lo = mid } else { hi = mid }
        }
        let a = samples[lo], b = samples[hi]
        let span = b.t - a.t
        let f = span > 0 ? (t - a.t) / span : 1
        return GhostSample(t: t, x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f,
                           pitch: a.pitch + (b.pitch - a.pitch) * f)
    }

    /// The flight as a line on the ground, for the planning screen.
    public var path: [PathPoint] { samples.map { PathPoint(x: $0.x, y: max(0, $0.y)) } }
}

/// The colours a player can pick. Players are called by their colour, so a
/// colour name is all the game ever needs to say who's who.
public enum PlayerColour: Int, CaseIterable, Codable, Sendable {
    case blue, green, purple, pink, yellow, teal

    public var name: String {
        switch self {
        case .blue: "Blue"
        case .green: "Green"
        case .purple: "Purple"
        case .pink: "Pink"
        case .yellow: "Yellow"
        case .teal: "Teal"
        }
    }
}

public struct Player: Sendable, Equatable {
    public var colour: PlayerColour
    /// Their farthest flight in this game: their ghost.
    public var best: GhostRun?
    /// Flights they've had in this game.
    public var flights = 0

    public init(colour: PlayerColour) {
        self.colour = colour
    }
}

/// A game of one to four players passing one device round. Each turn is one
/// throw; a round is everyone having had one. The leader is whoever's best
/// flight went farthest.
public struct Match: Sendable, Equatable {
    public static let maxPlayers = 4

    public private(set) var players: [Player]
    /// Whose turn it is, as an index into `players`.
    public private(set) var current = 0
    /// Counted from 1.
    public private(set) var round = 1
    /// How far each player flew in this round, nil until their turn.
    public private(set) var roundDistances: [Double?]

    /// `colours` are used in order for the first players; the rest get the
    /// first colours nobody has yet.
    public init(playerCount: Int, colours: [PlayerColour] = []) {
        let count = min(max(playerCount, 1), Self.maxPlayers)
        var chosen: [PlayerColour] = []
        for colour in colours where chosen.count < count && !chosen.contains(colour) {
            chosen.append(colour)
        }
        for colour in PlayerColour.allCases where chosen.count < count && !chosen.contains(colour) {
            chosen.append(colour)
        }
        players = chosen.map(Player.init(colour:))
        roundDistances = Array(repeating: nil, count: players.count)
    }

    public var isMultiplayer: Bool { players.count > 1 }
    public var currentPlayer: Player { players[current] }
    /// Whoever throws after the current player.
    public var nextPlayer: Player { players[(current + 1) % players.count] }
    /// The current player is the last one in the round.
    public var isLastInRound: Bool { current == players.count - 1 }

    /// Records the current player's flight. True when it's farther than
    /// their best before it, and so becomes their ghost.
    @discardableResult
    public mutating func record(_ run: GhostRun) -> Bool {
        players[current].flights += 1
        roundDistances[current] = run.distance
        if let best = players[current].best, best.distance >= run.distance { return false }
        players[current].best = run
        return true
    }

    /// Hands the device to the next player, starting a new round after the
    /// last one.
    public mutating func passTurn() {
        current += 1
        if current == players.count {
            current = 0
            round += 1
            roundDistances = Array(repeating: nil, count: players.count)
        }
    }

    /// Everyone whose best is the farthest: one player, or more on a tie.
    /// Empty until somebody has flown.
    public var leaders: [Int] { Self.farthest(players.map { $0.best?.distance }) }

    /// Whoever flew farthest in this round: one player, or more on a tie.
    public var roundLeaders: [Int] { Self.farthest(roundDistances) }

    private static func farthest(_ distances: [Double?]) -> [Int] {
        guard let top = distances.compactMap({ $0 }).max() else { return [] }
        return distances.indices.filter { distances[$0] == top }
    }

    /// The ghosts the current player races: their own best when playing
    /// alone; with others, everyone else's best and not their own.
    public var ghosts: [(player: Int, run: GhostRun)] {
        players.indices.compactMap { i -> (player: Int, run: GhostRun)? in
            guard let run = players[i].best else { return nil }
            if isMultiplayer && i == current { return nil }
            return (player: i, run: run)
        }
    }

    /// Gives player `index` the next colour along that nobody else has.
    public mutating func cycleColour(of index: Int) {
        guard players.indices.contains(index) else { return }
        let taken = Set(players.enumerated().filter { $0.offset != index }.map(\.element.colour))
        let all = PlayerColour.allCases
        var i = all.firstIndex(of: players[index].colour) ?? 0
        for _ in all.indices {
            i = (i + 1) % all.count
            if !taken.contains(all[i]) {
                players[index].colour = all[i]
                return
            }
        }
    }

    /// Puts back a best from an earlier session, for playing alone.
    public mutating func restoreBest(_ run: GhostRun?, for index: Int) {
        guard players.indices.contains(index) else { return }
        players[index].best = run
    }

    /// Same players and colours, scores cleared, back to round 1.
    public mutating func startOver() {
        self = Match(playerCount: players.count, colours: players.map(\.colour))
    }
}
