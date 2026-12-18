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

    /// `.ready` is the planning screen: he drags his prediction here before
    /// every throw.
    var phase: Phase = .ready
    private(set) var flightCount = 0

    // Prediction (M3). The line he drew, kept between flights so a relaunch
    // costs one tap; he can redraw it whenever he likes. The first throw
    // waits for one.
    var prediction: PredictedPath?
    /// How close the last flight's prediction came, if it had one.
    private(set) var lastResult: PredictionResult?
    /// The last flight's path, drawn faintly on the planning screen.
    private(set) var lastFlownPath: [PathPoint] = []

    var canThrow: Bool { prediction?.isUsable ?? false }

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
        let flown = scene.flownPath()
        lastFlownPath = flown
        lastResult = prediction.map {
            PredictionResult(predicted: $0, flown: flown, launchHeight: FlightScene.launchAltitude)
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
