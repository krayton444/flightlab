import Foundation
import FlightCore

/// Scripted runs for CI, started with the launch argument `-FLDemo <name>`.
/// Nobody can hold an iPad on a build server, so these drive the same stick
/// input a finger would, on a fixed timeline, while the workflow takes
/// screenshots and a screen recording. They also write each flight to a CSV in
/// the app's Documents folder so the numbers can be checked against the
/// Python reference.
///
/// Not reachable in normal use.
@MainActor
final class DemoDirector {
    private struct Step {
        let name: String
        let isReady: (DemoDirector) -> Bool
        let action: (DemoDirector) -> Void
    }

    private weak var model: GameModel?
    private var steps: [Step] = []
    private var stepIndex = 0
    private var sinceLastStep = 0.0
    private var clock = 0.0
    private var endedAt: Double?
    private let log: FileHandle?

    init(mode: String, model: GameModel) {
        self.model = model
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let logURL = docs.appendingPathComponent("demo-events.txt")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        log = try? FileHandle(forWritingTo: logURL)
        steps = Self.script(named: mode)
        // The earlier scripts were written for the best balance; only the
        // ballast script starts from the game's nose-heavy default.
        if mode != "m4" { model.ballast = Catalog.ballastSweetSpot }
        write("demo \(mode) started")
    }

    func tick(_ dt: Double) {
        clock += dt
        sinceLastStep += dt
        guard stepIndex < steps.count else { return }
        let step = steps[stepIndex]
        if step.isReady(self) {
            write(step.name)
            step.action(self)
            stepIndex += 1
            sinceLastStep = 0
        }
    }

    func flightEnded(_ outcome: GameModel.Outcome) {
        endedAt = clock
        write("flight \(model?.flightCount ?? 0) ended: \(outcome)")
        writeFlightCSV()
    }

    // MARK: - Scripts

    /// Stick values are -1...1, positive is pull. Timings were checked against
    /// the Python reference: the gentle script lands, the push script hits
    /// the ground nose-down, the stall script breaks the wing at about 4 s.
    static let gentle = Autopilot([(4, 6.5, 0.6), (12, 13.5, -0.55), (20, 22, 0.55)])
    static let pushIn = Autopilot([(1.5, 4, -1.0)])
    static let stall = Autopilot([(3, 5.5, 1.0)])

    private static func script(named mode: String) -> [Step] {
        let afterEnd = { (seconds: Double) in
            { (d: DemoDirector) -> Bool in
                guard case .ended = d.model?.phase, let t = d.endedAt else { return false }
                return d.clock - t >= seconds
            }
        }
        let wait = { (seconds: Double) in { (d: DemoDirector) -> Bool in d.sinceLastStep >= seconds } }

        switch mode {
        case "m1":
            return [
                Step(name: "launch gentle", isReady: wait(1.5)) { $0.model?.launch(autopilot: gentle) },
                Step(name: "relaunch push", isReady: afterEnd(2.5)) { $0.model?.launch(autopilot: pushIn) },
                Step(name: "done", isReady: afterEnd(3)) { _ in }
            ]
        case "m2":
            // Stall it on purpose, then watch the stall back at quarter speed
            // and stop on the moments worth looking at.
            return [
                Step(name: "launch stall", isReady: wait(1.5)) { $0.model?.launch(autopilot: stall) },
                Step(name: "replay from 2.5 s", isReady: afterEnd(2)) { d in
                    d.model?.openReplay()
                    d.model?.replayTime = 2.5
                },
                Step(name: "pause at deepest stall", isReady: { d in (d.model?.replayTime ?? 0) >= 7.0 }) { d in
                    guard let model = d.model else { return }
                    model.isReplayPlaying = false
                    if let t = model.scene.deepestStallTime() {
                        model.replayTime = t
                        d.write(String(format: "deepest stall at %.3f s", t))
                    }
                },
                Step(name: "scrub to 3.4 s, nose coming up", isReady: wait(8)) { $0.model?.replayTime = 3.4 },
                Step(name: "scrub to 6.3 s, flying again", isReady: wait(8)) { $0.model?.replayTime = 6.3 },
                Step(name: "done", isReady: wait(8)) { _ in }
            ]
        case "alt":
            // A hands-off glide from the cliff, stopping the clock on a few
            // heights so the screenshots show the camera pulling back, the
            // shadow and the house and trees for scale.
            let flown = { (t: Double) in { (d: DemoDirector) -> Bool in (d.model?.scene.simTime ?? 0) >= t } }
            let height = { (d: DemoDirector) -> Void in
                guard let scene = d.model?.scene else { return }
                d.write(String(format: "height %.1f m, zoom %.2f", scene.state.y, scene.liveZoom))
            }
            return [
                Step(name: "launch hands-off", isReady: wait(1.5)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "at 1 s, near the cliff top", isReady: flown(1), action: height),
                Step(name: "at 6 s, high over the house", isReady: flown(6), action: height),
                Step(name: "at 16 s, halfway down", isReady: flown(16), action: height),
                Step(name: "at 28 s, tree height", isReady: flown(28), action: height),
                Step(name: "at 34 s, low", isReady: flown(34), action: height),
                Step(name: "done", isReady: afterEnd(3)) { _ in }
            ]
        case "m3":
            // Predict, fly, see how close it was. A good guess for a
            // hands-off glide first, then a bad one (he thinks it'll climb)
            // for a flight pushed into the ground.
            let guess = { (points: [(Double, Double)]) in
                { (d: DemoDirector) -> Void in
                    var line = PredictedPath(start: PathPoint(x: 0, y: FlightScene.launchAltitude))
                    for (x, y) in points { line.extend(to: PathPoint(x: x, y: y)) }
                    line.finish()
                    d.model?.scene.setPrediction(line)
                }
            }
            let result = { (d: DemoDirector) -> Void in
                guard let r = d.model?.lastResult else { return d.write("no prediction") }
                d.write(String(format: "gap %.3f, %d stars", r.gap, r.stars))
            }
            return [
                Step(name: "plan: guess a long glide", isReady: wait(1.5),
                     action: guess([(60, 26), (160, 18), (270, 8), (370, 0)])),
                Step(name: "throw hands-off", isReady: wait(4)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "end card, close guess", isReady: afterEnd(2.5), action: result),
                Step(name: "replay at 16 s beside the guess", isReady: afterEnd(9)) { d in
                    d.model?.openReplay()
                    d.model?.isReplayPlaying = false
                    d.model?.replayTime = 16
                },
                Step(name: "plan again: last flight and old guess", isReady: wait(8)) { $0.model?.plan() },
                Step(name: "plan: guess it climbs", isReady: wait(5),
                     action: guess([(40, 36), (120, 38), (250, 25), (330, 10)])),
                Step(name: "throw pushed in", isReady: wait(4)) { $0.model?.launch(autopilot: pushIn) },
                Step(name: "end card, far-off guess", isReady: afterEnd(2.5), action: result),
                Step(name: "replay at 3 s, guess far above", isReady: afterEnd(9)) { d in
                    d.model?.openReplay()
                    d.model?.isReplayPlaying = false
                    d.model?.replayTime = 3
                },
                Step(name: "done", isReady: wait(8)) { _ in }
            ]
        case "m4":
            // Three balances, each predicted and flown hands-off: the
            // nose-heavy start (steady, short), the best spot (long), and
            // too far back (it pitches up, stalls and tumbles). The replay of
            // the last one stops where the balance point has moved behind
            // the neutral point's safe margin.
            let guess = { (points: [(Double, Double)]) in
                { (d: DemoDirector) -> Void in
                    var line = PredictedPath(start: PathPoint(x: 0, y: FlightScene.launchAltitude))
                    for (x, y) in points { line.extend(to: PathPoint(x: x, y: y)) }
                    line.finish()
                    d.model?.scene.setPrediction(line)
                }
            }
            let result = { (d: DemoDirector) -> Void in
                guard let m = d.model else { return }
                let r = m.lastResult
                d.write(String(format: "balance %.3f m, flew %.0f m, %d stars",
                               m.ballast, m.lastFlownPath.last?.x ?? 0, r?.stars ?? -1))
            }
            let balance = { (cg: Double) in { (d: DemoDirector) -> Void in d.model?.ballast = cg } }
            return [
                Step(name: "plan: nose-heavy start, guess", isReady: wait(1.5),
                     action: guess([(80, 22), (200, 10), (300, 0)])),
                Step(name: "hangar: steady, weight forward", isReady: wait(2.5)) { _ in },
                Step(name: "throw nose-heavy", isReady: wait(2)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "end card, nose-heavy", isReady: afterEnd(2.5), action: result),
                Step(name: "plan again", isReady: afterEnd(7)) { $0.model?.plan() },
                Step(name: "slide the weight back", isReady: wait(2), action: balance(Catalog.ballastSweetSpot)),
                Step(name: "guess further", isReady: wait(2),
                     action: guess([(60, 26), (160, 18), (270, 8), (370, 0)])),
                Step(name: "hangar: best balance", isReady: wait(2.5)) { _ in },
                Step(name: "throw best balance", isReady: wait(2)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "end card, best balance", isReady: afterEnd(2.5), action: result),
                Step(name: "plan again", isReady: afterEnd(7)) { $0.model?.plan() },
                Step(name: "slide the weight too far back", isReady: wait(2), action: balance(-0.072)),
                Step(name: "hangar: tumbles", isReady: wait(2.5)) { _ in },
                Step(name: "throw tail-heavy", isReady: wait(2)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "end card, tail-heavy", isReady: afterEnd(2.5), action: result),
                Step(name: "replay, nose pitching up", isReady: afterEnd(7)) { d in
                    d.model?.openReplay()
                    d.model?.isReplayPlaying = false
                    d.model?.replayTime = 2.0
                },
                Step(name: "replay at 2 s, nose up and slowing", isReady: wait(6)) { _ in },
                Step(name: "scrub to 7.3 s, second pitch-up", isReady: wait(2)) { $0.model?.replayTime = 7.3 },
                Step(name: "replay at 7.3 s", isReady: wait(6)) { _ in },
                Step(name: "done", isReady: wait(3)) { _ in }
            ]
        case "crash":
            // Nose it into the ground hard enough to break it up, look at the
            // wreck, then watch the breakup back at quarter speed, stopping
            // on a few moments, scrub back to before the impact, and fly
            // again. Each moment is held for several seconds because the
            // simulator's screenshots lag while it is recording video.
            let impact = { (d: DemoDirector) in d.model?.scene.recordingDuration ?? 0 }
            let at = { (offset: Double) -> (DemoDirector) -> Void in
                { (d: DemoDirector) -> Void in
                    if let model = d.model { model.replayTime = impact(d) + offset }
                }
            }
            let hold = 10.0
            return [
                Step(name: "launch push", isReady: wait(1.5)) { $0.model?.launch(autopilot: pushIn) },
                Step(name: "live crash", isReady: afterEnd(0.1)) { d in
                    let broke = d.model?.scene.brokeUp ?? false
                    d.write(broke ? "it broke up" : "it did not break up")
                },
                Step(name: "live wreck at rest", isReady: afterEnd(4)) { _ in },
                Step(name: "replay from 0.4 s before impact", isReady: afterEnd(4 + hold)) { d in
                    d.model?.openReplay()
                    at(-0.4)(d)
                },
                Step(name: "pause 0.12 s after impact", isReady: { d in
                    (d.model?.replayTime ?? 0) >= impact(d) + 0.12
                }) { d in
                    d.model?.isReplayPlaying = false
                    at(0.12)(d)
                },
                Step(name: "scrub to 0.45 s after impact", isReady: wait(hold), action: at(0.45)),
                Step(name: "scrub to 1.8 s after impact, at rest", isReady: wait(hold), action: at(1.8)),
                Step(name: "scrub back to 0.1 s before impact", isReady: wait(hold), action: at(-0.1)),
                Step(name: "fly again", isReady: wait(hold)) { d in
                    d.model?.closeReplay()
                    d.model?.launch(autopilot: gentle)
                },
                Step(name: "done", isReady: wait(hold)) { _ in }
            ]
        default:
            return [
                Step(name: "launch stall", isReady: wait(1.5)) { $0.model?.launch(autopilot: stall) },
                Step(name: "done", isReady: afterEnd(3)) { _ in }
            ]
        }
    }

    // MARK: - Output

    private func write(_ line: String) {
        let text = String(format: "%8.2f  ", clock) + line + "\n"
        log?.write(Data(text.utf8))
    }

    private func writeFlightCSV() {
        guard let model else { return }
        let rows = model.scene.recording.map(FlightLogRow.init)
        guard !rows.isEmpty else { return }
        var csv = "t,x,y,speed,pitch_deg,aoa_body_deg,wing_aoa_deg,wing_stall,stick,elevator_deg\n"
        for r in rows {
            csv += String(format: "%.4f,%.3f,%.3f,%.3f,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f\n",
                          r.time, r.x, r.y, r.speed, r.pitchDegrees, r.bodyAoADegrees,
                          r.wingAoADegrees, r.wingStall, r.stick, r.elevatorDegrees)
        }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = docs.appendingPathComponent("flight-\(model.flightCount).csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
    }
}
