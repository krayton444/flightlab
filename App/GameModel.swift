import Foundation
import Observation
import FlightCore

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
    }

    /// Launch, or relaunch, from the cliff edge. Immediate, so a crash costs
    /// the player under two seconds.
    func launch(autopilot: Autopilot? = nil) {
        isReplayPlaying = false
        flightCount += 1
        scene.launch(autopilot: autopilot)
        phase = .flying
    }

    func flightEnded(_ outcome: Outcome) {
        lastOutcome = outcome
        lastFlownPath = scene.flownPath()
        let distance = max(0, scene.state.x)
        lastDistance = distance
        lastWasBest = distance > (bestDistance ?? 0)
        if lastWasBest {
            bestDistance = distance
            if demo == nil { UserDefaults.standard.set(distance, forKey: Self.bestKey) }
        }
        lastResult = guess.map { LandingResult(guess: $0, flownDistance: distance) }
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

    /// Back to the planning screen, for the next throw.
    func plan() {
        isReplayPlaying = false
        phase = .ready
        scene.enterPlanning()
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
