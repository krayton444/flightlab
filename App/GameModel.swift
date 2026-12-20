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
        /// A bomb run ends when the bomb goes off.
        case exploded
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

    /// `.ready` is the planning screen: the hangar, the course with its star
    /// flags, and the Throw button.
    var phase: Phase = .ready
    private(set) var flightCount = 0

    /// Stars the last flight earned: one for each flag it got past.
    private(set) var lastStars = 0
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

    // Players (pass-and-play). One to four take turns on this device. Alone,
    // he races his own best flight, kept between launches; with others, each
    // races everyone else's best, and a game lasts until the player count
    // changes or they start over.
    private(set) var match = Match(playerCount: 1)
    /// The players panel is open on the planning screen.
    var showingPlayers = false
    /// What each player had set up when they passed the device on: their
    /// plane, their ballast and their last flight, given back on their turn.
    private struct Seat {
        var plane: Plane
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

    // His plane (M5): the parts, paint and name he picks in the hangar.
    // Alone, it's kept on the device between launches.
    var plane = Plane.starter {
        didSet {
            guard plane != oldValue else { return }
            if plane.build != oldValue.build { refreshBands() }
            scene.setPlane(plane, ballast: ballast)
            savePlane()
        }
    }
    /// What the next throw is for: distance, the strip or the drop. Kept on
    /// the device between launches.
    var mission: Mission = .distance {
        didSet {
            guard mission != oldValue else { return }
            scene.setMission(mission)
            refreshGhosts()
            if demo == nil { UserDefaults.standard.set(mission.rawValue, forKey: Self.missionKey) }
        }
    }
    private static let missionKey = "FLMission"
    /// The bomb run's bomb has been let go this flight.
    private(set) var bombDropped = false
    /// How the last mission went, in a few words for the end card.
    private(set) var missionResult = ""
    /// A second line under it, when there's something worth seeing: on a
    /// bomb run, how far the bomb carried on forward as it fell.
    private(set) var missionDetail = ""

    /// The parts picker is open on the planning screen.
    var showingBuilder = false
    private static let planeKey = "FLPlane"

    // Ballast (M4). Where he slides the lead weight in the hangar. It
    // starts nose-heavy: steady and easy, but steep and short, so there is
    // distance to win by sliding the weight back, and a cliff past the best
    // spot where it porpoises and then tumbles. The slider's value is the
    // centre of gravity it gives the starting glider; other parts weigh
    // different amounts in different places, so it gives them their own.
    nonisolated static let startingBallast = -0.035
    /// Aft of this the starting glider porpoises (measured, see
    /// Docs/PHYSICS.md); aft of `Catalog.ballastDepartureThreshold` it
    /// tumbles.
    nonisolated static let porpoiseThreshold = -0.058
    var ballast: Double = GameModel.startingBallast {
        didSet {
            scene.setPlane(plane, ballast: ballast)
            if ballast != oldValue { saveBallast() }
        }
    }
    private static let ballastKey = "FLBallast"
    /// What a hands-off throw does at every slider position, for this
    /// plane's parts: the colours on the ballast track.
    private(set) var bands: [Ballast.Stability] = []
    var stability: Ballast.Stability { HandsOff.reading(bands, at: ballast) }
    /// Fill of the stability meter: static margin against the starting
    /// glider's margin with the weight all the way forward.
    var stabilityFraction: Double {
        Ballast.meterFraction(staticMargin: Catalog.airframe(for: plane.build, ballast: ballast).staticMargin,
                              fullForwardMargin: Self.fullForwardMargin)
    }
    nonisolated static let fullForwardMargin =
        Catalog.referenceGlider(centreOfGravityX: Catalog.ballastRange.upperBound).staticMargin

    /// The hands-off check for each set of parts, worked out once per set,
    /// off the main thread: two dozen throws take a moment.
    private var bandCache: [PlaneBuild: [Ballast.Stability]] = [:]
    @ObservationIgnored private var bandsTask: Task<Void, Never>?
    /// True while the check for the current parts is still running.
    var checkingBands: Bool { bandCache[plane.build] == nil }

    private func refreshBands() {
        let build = plane.build
        if let cached = bandCache[build] {
            bands = cached
            return
        }
        bandsTask?.cancel()
        bandsTask = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) {
                HandsOff.bands(for: build)
            }.value
            guard let self else { return }
            self.bandCache[build] = result
            if self.plane.build == build { self.bands = result }
        }
    }

    /// Works out every set of parts in the background, so the track is
    /// ready the moment he swaps one.
    private func warmBands() {
        Task { [weak self] in
            for wing in PlaneBuild.Wing.allCases {
                for tail in PlaneBuild.Tail.allCases {
                    for body in PlaneBuild.Body.allCases {
                        for nose in PlaneBuild.Nose.allCases {
                            let build = PlaneBuild(wing: wing, tail: tail, body: body, nose: nose)
                            guard let self, self.bandCache[build] == nil else { continue }
                            let result = await Task.detached(priority: .utility) {
                                HandsOff.bands(for: build)
                            }.value
                            self.bandCache[build] = result
                            if self.plane.build == build { self.bands = result }
                        }
                    }
                }
            }
        }
    }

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
        } else {
            if UserDefaults.standard.object(forKey: Self.bestKey) != nil {
                bestDistance = UserDefaults.standard.double(forKey: Self.bestKey)
            }
            if let data = UserDefaults.standard.data(forKey: Self.planeKey),
               let saved = try? JSONDecoder().decode(Plane.self, from: data) {
                plane = saved
            }
            if let raw = UserDefaults.standard.string(forKey: Self.missionKey),
               let saved = Mission(rawValue: raw) {
                mission = saved
            }
            // The lead goes where he left it for that plane.
            if UserDefaults.standard.object(forKey: Self.ballastKey) != nil {
                let saved = UserDefaults.standard.double(forKey: Self.ballastKey)
                ballast = min(max(saved, Catalog.ballastRange.lowerBound), Catalog.ballastRange.upperBound)
            }
        }
        // Observers don't run in init: put the plane in the scene by hand.
        scene.setPlane(plane, ballast: ballast)
        scene.setMission(mission)
        refreshBands()
        warmBands()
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
            ? Seat(plane: plane, ballast: ballast, lastFlownPath: lastFlownPath)
            : seats[0]
        match = Match(playerCount: count, colours: colours)
        seats = (0 ..< count).map { i in i == 0 ? first : Seat(plane: .starter, ballast: Self.startingBallast) }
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
        // The ghosts race for distance; a mission has its own mark.
        guard mission == .distance else {
            scene.setGhosts([])
            return
        }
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
        seats[match.current] = Seat(plane: plane, ballast: ballast, lastFlownPath: lastFlownPath)
    }

    private func loadSeat() {
        guard seats.indices.contains(match.current) else { return }
        let seat = seats[match.current]
        plane = seat.plane
        ballast = seat.ballast
        lastFlownPath = seat.lastFlownPath
        lastStars = 0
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
        showingBuilder = false
        flightCount += 1
        bombDropped = false
        scene.launch(autopilot: autopilot)
        phase = .flying
    }

    /// Lets the bomb go, on a bomb run.
    func dropBomb() {
        guard phase == .flying, scene.dropBomb() else { return }
        bombDropped = true
    }

    func flightEnded(_ outcome: Outcome) {
        lastOutcome = outcome
        lastFlownPath = scene.flownPath()
        let distance = max(0, scene.state.x)
        lastDistance = distance
        guard mission == .distance else {
            missionEnded(outcome, distance: distance)
            return
        }
        // The one-player best is his alone: a group game doesn't touch it.
        if !match.isMultiplayer {
            lastWasBest = distance > (bestDistance ?? 0)
            if lastWasBest {
                bestDistance = distance
                if demo == nil { UserDefaults.standard.set(distance, forKey: Self.bestKey) }
            }
        }
        lastStars = StarFlags.stars(forDistance: distance)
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

    /// A mission's stars and result. Distance bests and ghosts are for the
    /// distance game only, so a mission leaves them alone.
    private func missionEnded(_ outcome: Outcome, distance: Double) {
        lastWasBest = false
        missionDetail = ""
        switch mission {
        case .distance:
            break
        case .strip:
            let gentle = outcome == .landed && scene.touchdownGentle
            lastStars = LandingStrip.stars(touchdownX: distance, gentle: gentle)
            let miss = LandingStrip.miss(touchdownX: distance)
            let where_ = miss == 0 ? "on the strip"
                : "\(FeetText.feet(abs(miss), step: 5)) \(miss < 0 ? "short of" : "past") the strip"
            missionResult = gentle ? (miss == 0 ? "Landed on the strip!" : "Landed \(where_)")
                                   : "Came down \(where_)"
        case .drop:
            if outcome == .exploded, let hit = scene.bombImpact {
                let x = hit.x
                lastStars = DropTarget.stars(landingX: x)
                let off = Feet.fromMetres(abs(x - DropTarget.x))
                let miss = "\(FeetText.label(feet: Int(off.rounded()))) \(x < DropTarget.x ? "short" : "past")"
                switch DropTarget.reaction(stars: lastStars) {
                case .flattened: missionResult = "Direct hit! The shed is flattened"
                case .roofOff: missionResult = "Blew the roof off! \(miss)"
                case .rocked: missionResult = "Rocked the shed! \(miss)"
                case .none: missionResult = "Missed the shed: \(miss)"
                }
                if let release = scene.bombReleaseX {
                    let ahead = Feet.fromMetres(x - release)
                    missionDetail = "It kept going \(FeetText.label(feet: Int((ahead / 5).rounded() * 5))) forward as it fell"
                }
            } else {
                lastStars = 0
                missionResult = scene.bombDropped ? "The plane came down before the bomb"
                    : "The bomb never left the plane"
            }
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

    /// Alone, his plane is kept for next time. The first player's plane in
    /// a game is his too, so it's kept from that seat as well.
    private func savePlane() {
        guard demo == nil, !match.isMultiplayer || match.current == 0,
              let data = try? JSONEncoder().encode(plane) else { return }
        UserDefaults.standard.set(data, forKey: Self.planeKey)
    }

    /// The lead's place is kept with the plane, from the same seat.
    private func saveBallast() {
        guard demo == nil, !match.isMultiplayer || match.current == 0 else { return }
        UserDefaults.standard.set(ballast, forKey: Self.ballastKey)
    }

    func toggleReplayPlaying() {
        if !isReplayPlaying && replayTime >= replayDuration { replayTime = 0 }
        isReplayPlaying.toggle()
    }
}
