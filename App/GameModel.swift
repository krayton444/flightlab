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
    }

    var phase: Phase = .ready
    private(set) var flightCount = 0

    @ObservationIgnored let scene: FlightScene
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
        flightCount += 1
        scene.launch(autopilot: autopilot)
        phase = .flying
    }

    func flightEnded(_ outcome: Outcome) {
        phase = .ended(outcome)
        demo?.flightEnded(outcome)
    }
}
