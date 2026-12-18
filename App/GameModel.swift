import Foundation
import Observation
import FlightCore
import SpriteKit

/// App state shared between the SwiftUI shell and the SpriteKit scene.
@MainActor
@Observable
final class GameModel {
    enum Outcome: Equatable {
        case landed
        case crashed
    }

    enum Phase: Equatable {
        case ready
        case flying
        case ended(Outcome)
        case replay
    }

    /// Replay runs at quarter speed: a stall resolves in under a second, too
    /// fast to see cause and effect at full speed.
    static let replaySpeed = 0.25

    /// `.ready` is the planning screen: he taps where he thinks it'll land
    /// before every throw.
    var phase: Phase = .ready
    private(set) var flightCount = 0

    // Prediction (M3). Where he tapped, kept between flights so a relaunch
    // costs one tap; he can move it whenever he likes. The first throw waits
    // for one.
    var guess: LandingGuess?
    /// How close the last flight's guess came, if it had one.
    private(set) var lastResult: LandingResult?
    /// The last flight's path, drawn faintly on the planning screen.
    private(set) var lastFlownPath: [PathPoint] = []
    /// How far the last flight got along the ground, in metres.
    private(set) var lastDistance = 0.0
    /// His longest flight so far, in metres, kept on the device between
    /// launches. Scripted CI runs keep their own and don't touch it.
    private(set) var bestDistance: Double?
    /// The last flight went further than any before it.
    private(set) var lastWasBest = false
    private static let bestKey = "FLBestDistance"

    var canThrow: Bool { guess != nil }

    // Players (pass-and-play). One to four take turns on this device. Alone,
    // he races his own best flight, kept between launches; with others, each
    // races everyone else's best, and a game lasts until the player count
    // changes or they start over.
    private(set) var match = Match(playerCount: 1)
    /// The players panel is open on the planning screen.
    var showingPlayers = false
    /// What each player had set up when they passed the device on: their
    /// guess, their ballast and their last flight, given back on their turn.
    private struct Seat {
        var guess: LandingGuess?
        var ballast: Double
        var lastFlownPath: [PathPoint] = []
    }
    private var seats: [Seat] = []
    /// Set after the last player in a round has flown: who's ahead.
    private(set) var roundWinners: [Int] = []
    /// The round that `roundWinners` is for.
    private(set) var finishedRound = 0
    private static let ghostKey = "FLBestGhost"
    /// Alone, his best is a gold ghost: the mark to beat.
    static let soloGhostColour = SKColor(red: 1.0, green: 0.78, blue: 0.15, alpha: 1)

    /// The best distance to show on the end card: alone, his best ever;
    /// with others, the current player's best in this game.
    var shownBest: Double? {
        match.isMultiplayer ? match.currentPlayer.best?.distance : bestDistance
    }

    // Ballast (M4). The centre of gravity he sets with the slider in the
    // hangar. It starts nose-heavy: steady and easy, but steep and short, so
    // there is distance to win by sliding the weight back, and a cliff past
    // the best spot where it porpoises and then tumbles.
    nonisolated static let startingBallast = -0.035
    /// Aft of this it porpoises (measured, see Docs/PHYSICS.md); aft of
    /// `Catalog.ballastDepartureThreshold` it tumbles.
    nonisolated static let porpoiseThreshold = -0.058
    var ballast: Double = GameModel.startingBallast {
        didSet { scene.setBallast(centreOfGravityX: ballast) }
    }
    var stability: Ballast.Stability {
        Ballast.stability(centreOfGravity: ballast, departsAft: Catalog.ballastDepartureThreshold,
                          porpoisesAft: Self.porpoiseThreshold)
    }
    /// Fill of the stability meter: static margin against the margin with
    /// the weight all the way forward.
    var stabilityFraction: Double {
        Ballast.meterFraction(staticMargin: Catalog.referenceGlider(centreOfGravityX: ballast).staticMargin,
                              fullForwardMargin: Self.fullForwardMargin)
    }
    nonisolated static let fullForwardMargin =
        Catalog.referenceGlider(centreOfGravityX: Catalog.ballastRange.upperBound).staticMargin

    // Replay state. The scene advances `replayTime` while playing; the
    // scrubber sets it directly.
    var replayTime = 0.0
    var isReplayPlaying = false
    private(set) var replayDuration = 0.0
    private(set) var stallIntervals: [ClosedRange<Double>] = []
    private var lastOutcome: Outcome = .landed

    let scene: FlightScene
    @ObservationIgnored private(set) var demo: DemoDirector?

    init() {
        let scene = FlightScene(size: CGSize(width: 1080, height: 810))
        self.scene = scene
        scene.model = self
        if let mode = UserDefaults.standard.string(forKey: "FLDemo") {
            demo = DemoDirector(mode: mode, model: self)
        } else if UserDefaults.standard.object(forKey: Self.bestKey) != nil {
            bestDistance = UserDefaults.standard.double(forKey: Self.bestKey)
        }
        restoreSoloGhost()
        refreshGhosts()
    }

    // MARK: - Players

    /// One to four players. A new count starts a new game; going back to
    /// one brings back his own best ghost.
    func setPlayerCount(_ count: Int) {
        let count = min(max(count, 1), Match.maxPlayers)
        guard count != match.players.count, phase == .ready else { return }
        let colours = match.players.map(\.colour)
        // Player 1 keeps their own setup; it's on screen only on their turn.
        saveSeat()
        let first = match.current == 0 || !seats.indices.contains(0)
            ? Seat(guess: guess, ballast: ballast, lastFlownPath: lastFlownPath)
            : seats[0]
        match = Match(playerCount: count, colours: colours)
        seats = (0 ..< count).map { i in i == 0 ? first : Seat(guess: nil, ballast: Self.startingBallast) }
        loadSeat()
        roundWinners = []
        finishedRound = 0
        if count == 1 { restoreSoloGhost() }
        refreshGhosts()
    }

    /// Gives a player the next free colour.
    func cycleColour(of index: Int) {
        match.cycleColour(of: index)
        refreshGhosts()
    }

    /// Same players and colours, scores wiped, first player's turn.
    func startOver() {
        guard match.isMultiplayer, phase == .ready else { return }
        saveSeat()
        match.startOver()
        roundWinners = []
        finishedRound = 0
        loadSeat()
        refreshGhosts()
    }

    func colourName(of index: Int) -> String { match.players[index].colour.name }

    private func restoreSoloGhost() {
        guard demo == nil, !match.isMultiplayer,
              let data = UserDefaults.standard.data(forKey: Self.ghostKey),
              let run = try? JSONDecoder().decode(GhostRun.self, from: data) else { return }
        match.restoreBest(run, for: 0)
    }

    private func refreshGhosts() {
        let solo = !match.isMultiplayer
        scene.setGhosts(match.ghosts.map { ghost in
            let colour = match.players[ghost.player].colour
            // Alone, it's "Your best" only when it is the best figure shown:
            // a best saved before ghosts came in has no ghost to match it.
            let isBest = bestDistance.map { abs($0 - ghost.run.distance) < 0.01 } ?? true
            return FlightScene.Ghost(run: ghost.run,
                                     colour: solo ? Self.soloGhostColour : colour.skColour,
                                     label: solo ? (isBest ? "Your best" : "Your ghost") : colour.name)
        })
    }

    private func saveSeat() {
        guard seats.indices.contains(match.current) else { return }
        seats[match.current] = Seat(guess: guess, ballast: ballast, lastFlownPath: lastFlownPath)
    }

    private func loadSeat() {
        guard seats.indices.contains(match.current) else { return }
        let seat = seats[match.current]
        guess = seat.guess
        ballast = seat.ballast
        lastFlownPath = seat.lastFlownPath
        lastResult = nil
    }

    /// Hands the device to the next player.
    private func passTurn() {
        saveSeat()
        match.passTurn()
        loadSeat()
        roundWinners = []
    }

    /// Launch, or relaunch, from the cliff edge. Immediate, so a crash costs
    /// the player under two seconds.
    func launch(autopilot: Autopilot? = nil) {
        isReplayPlaying = false
        showingPlayers = false
        flightCount += 1
        scene.launch(autopilot: autopilot)
        phase = .flying
    }

    func flightEnded(_ outcome: Outcome) {
        lastOutcome = outcome
        lastFlownPath = scene.flownPath()
        let distance = max(0, scene.state.x)
        lastDistance = distance
        // The one-player best is his alone: a group game doesn't touch it.
        if !match.isMultiplayer {
            lastWasBest = distance > (bestDistance ?? 0)
            if lastWasBest {
                bestDistance = distance
                if demo == nil { UserDefaults.standard.set(distance, forKey: Self.bestKey) }
            }
        }
        lastResult = guess.map { LandingResult(guess: $0, flownDistance: distance) }
        let run = scene.ghostRun()
        let newGhost = match.record(run)
        if match.isMultiplayer {
            lastWasBest = newGhost
            if match.isLastInRound {
                roundWinners = match.roundLeaders
                finishedRound = match.round
            }
        } else if newGhost, demo == nil, let data = try? JSONEncoder().encode(run) {
            UserDefaults.standard.set(data, forKey: Self.ghostKey)
        }
        phase = .ended(outcome)
        demo?.flightEnded(outcome)
    }

    func openReplay() {
        guard case .ended = phase, scene.recordingDuration > 0 else { return }
        scene.enterReplay()
        replayDuration = scene.replayDuration
        stallIntervals = scene.stallIntervals()
        replayTime = 0
        isReplayPlaying = true
        phase = .replay
    }

    /// Back to the planning screen, for the next throw: the next player's,
    /// when there's more than one.
    func plan() {
        isReplayPlaying = false
        let afterFlight = phase != .ready
        phase = .ready
        scene.enterPlanning()
        if afterFlight && match.isMultiplayer { passTurn() }
        refreshGhosts()
    }

    func closeReplay() {
        guard phase == .replay else { return }
        isReplayPlaying = false
        scene.exitReplay()
        phase = .ended(lastOutcome)
    }

    func toggleReplayPlaying() {
        if !isReplayPlaying && replayTime >= replayDuration { replayTime = 0 }
        isReplayPlaying.toggle()
    }
}
