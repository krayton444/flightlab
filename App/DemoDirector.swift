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
    /// Lines written to the event log, and where ci/demo.sh notes each
    /// screenshot it has taken for one: on a busy runner a screenshot can
    /// take most of a minute, so a step can wait for it.
    private var eventsWritten = 0
    private let shotsURL: URL

    init(mode: String, model: GameModel) {
        self.model = model
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let logURL = docs.appendingPathComponent("demo-events.txt")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        log = try? FileHandle(forWritingTo: logURL)
        shotsURL = docs.appendingPathComponent("demo-shots.txt")
        steps = Self.script(named: mode)
        // The earlier scripts were written for the best balance; only the
        // ballast script starts from the game's nose-heavy default. Every
        // script starts from the starting glider, whatever was saved.
        if mode != "m4" { model.ballast = Catalog.ballastSweetSpot }
        // Day for the screenshots, but the altitude glide shows the sunset.
        model.scene.setTimeOfDay(mode == "alt" ? .sunset : .day)
        write("demo \(mode) started")
    }

    func tick(_ dt: Double) {
        clock += dt
        sinceLastStep += dt
        // A hold for a screenshot lasts until the screenshot is in.
        if let scene = model?.scene, scene.demoHold > 0, scene.demoHold < 0.5,
           !lastEventShot, sinceLastStep < Self.longestShotWait {
            scene.demoHold = 0.5
        }
        guard stepIndex < steps.count else { return }
        let step = steps[stepIndex]
        if step.isReady(self) {
            // A named step writes a line, and each line costs a screenshot.
            if !step.name.isEmpty { write(step.name) }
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
            // A hands-off glide from the cliff, freezing it on a few heights
            // long enough for the screenshots to show the camera pulling
            // back, the shadow and the house and trees for scale.
            let flown = { (t: Double) in { (d: DemoDirector) -> Bool in (d.model?.scene.simTime ?? 0) >= t } }
            let height = { (d: DemoDirector) -> Void in
                guard let scene = d.model?.scene else { return }
                scene.demoHold = 14
                NSLog("FLDemo height %.1f m, zoom %.2f", scene.state.y, scene.liveZoom)
            }
            return [
                Step(name: "launch hands-off", isReady: wait(1.5)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "at 1 s, near the cliff top", isReady: flown(1), action: height),
                Step(name: "at 6 s, high up", isReady: flown(6), action: height),
                Step(name: "at 16 s, halfway down", isReady: flown(16), action: height),
                Step(name: "at 28 s, tree height", isReady: flown(28), action: height),
                Step(name: "at 34 s, low", isReady: flown(34), action: height),
                Step(name: "done", isReady: afterEnd(3)) { _ in }
            ]
        case "m3":
            // The parts picker. Open it on the starting glider, build a big
            // nose-weighted glider and paint it, set the ballast where its
            // track is steady and throw it; then a propeller plane; then the
            // tail off, which tumbles. Long waits because the simulator's
            // screenshots run seconds behind while it records.
            let ready = { (d: DemoDirector) -> Bool in
                d.sinceLastStep >= 1.5 && !(d.model?.checkingBands ?? true)
            }
            let balance = { (d: DemoDirector) -> Void in
                guard let m = d.model else { return }
                m.ballast = HandsOff.middleOfSteady(m.bands) ?? Catalog.ballastSweetSpot
                NSLog("FLDemo %@ ballast %.3f reads %@", m.plane.name as NSString, m.ballast,
                      HangarPanel.word(for: m.stability) as NSString)
            }
            let result = { (d: DemoDirector) -> Void in
                guard let m = d.model else { return }
                d.write(String(format: "%@ flew %.0f m, %d stars", m.plane.name, m.lastDistance, m.lastStars))
            }
            let flown = { (t: Double) in { (d: DemoDirector) -> Bool in (d.model?.scene.simTime ?? 0) >= t } }
            return [
                Step(name: "", isReady: wait(1.5)) { $0.model?.showingBuilder = true },
                Step(name: "builder: the starting glider", isReady: wait(1.5)) { _ in },
                Step(name: "", isReady: waitForShot(4)) { d in
                    d.model?.plane.build = PlaneBuild(wing: .small, tail: .large, body: .short)
                },
                Step(name: "builder: small wing, short body", isReady: wait(1.5)) { _ in },
                Step(name: "", isReady: waitForShot(4)) { d in
                    d.model?.plane.build = PlaneBuild(wing: .large, tail: .large, body: .short)
                },
                Step(name: "builder: large wing, short body", isReady: wait(1.5)) { _ in },
                Step(name: "", isReady: waitForShot(6)) { d in
                    guard let m = d.model else { return }
                    m.plane.build = PlaneBuild(wing: .large, tail: .large, body: .long, nose: .weight)
                    m.plane.bodyPaint = .green
                    m.plane.wingPaint = .white
                    m.plane.name = "Hawk"
                },
                Step(name: "builder: big wing, big tail, nose weight", isReady: wait(1.5)) { _ in },
                Step(name: "", isReady: { d in waitForShot(6)(d) && ready(d) }) { d in
                    d.model?.showingBuilder = false
                    balance(d)
                },
                Step(name: "hangar: balanced for the heavy nose", isReady: wait(1.5)) { _ in },
                Step(name: "throw hands-off", isReady: waitForShot(6)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "flying with the heavy nose", isReady: flown(10)) { $0.model?.scene.demoHold = 12 },
                Step(name: "end card, Hawk", isReady: afterEnd(2.5), action: result),
                Step(name: "", isReady: afterEnd(16)) { d in
                    d.model?.plan()
                    d.model?.plane.build.nose = .propeller
                    d.model?.plane.name = "Buzz"
                    d.model?.plane.bodyPaint = .purple
                    d.model?.plane.wingPaint = .yellow
                },
                Step(name: "", isReady: ready, action: balance),
                Step(name: "hangar: propeller", isReady: wait(1.5)) { _ in },
                Step(name: "throw with the motor", isReady: waitForShot(6)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "motor running", isReady: flown(2)) { $0.model?.scene.demoHold = 10 },
                Step(name: "end card, Buzz", isReady: afterEnd(2.5), action: result),
                Step(name: "", isReady: afterEnd(16)) { d in
                    d.model?.plan()
                    d.model?.plane.build.tail = .none
                    d.model?.plane.name = "No Tail"
                },
                Step(name: "hangar: no tail, tumbles", isReady: ready) { _ in },
                Step(name: "throw without a tail", isReady: waitForShot(6)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "end card, no tail", isReady: afterEnd(2.5), action: result),
                Step(name: "done", isReady: afterEnd(14)) { _ in }
            ]
        case "m4":
            // Three balances, each flown hands-off: the nose-heavy start
            // (steady, short), the best spot (long), and too far back (it
            // pitches up, stalls and tumbles). The replay of the last one
            // stops where the balance point has moved behind the neutral
            // point's safe margin.
            let result = { (d: DemoDirector) -> Void in
                guard let m = d.model else { return }
                NSLog("FLDemo balance %.3f m, flew %.0f m, %d stars", m.ballast, m.lastDistance, m.lastStars)
            }
            let balance = { (cg: Double) in { (d: DemoDirector) -> Void in d.model?.ballast = cg } }
            return [
                Step(name: "hangar: nose-heavy, steady", isReady: wait(1.5)) { _ in },
                Step(name: "", isReady: wait(12)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "end card, nose-heavy", isReady: afterEnd(2.5), action: result),
                Step(name: "", isReady: afterEnd(20)) { $0.model?.plan() },
                Step(name: "", isReady: wait(1.5), action: balance(Catalog.ballastSweetSpot)),
                Step(name: "hangar: best balance", isReady: wait(1.5)) { _ in },
                Step(name: "", isReady: wait(12)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "end card, best balance", isReady: afterEnd(2.5), action: result),
                Step(name: "", isReady: afterEnd(20)) { $0.model?.plan() },
                Step(name: "", isReady: wait(1.5), action: balance(-0.072)),
                Step(name: "hangar: too far back, tumbles", isReady: wait(1.5)) { _ in },
                Step(name: "", isReady: wait(12)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "end card, tail-heavy", isReady: afterEnd(2.5), action: result),
                Step(name: "", isReady: afterEnd(20)) { d in
                    d.model?.openReplay()
                    d.model?.isReplayPlaying = false
                    d.model?.replayTime = 2.0
                },
                Step(name: "replay at 2 s, nose up and slowing", isReady: wait(1.5)) { _ in },
                Step(name: "", isReady: wait(14)) { $0.model?.replayTime = 7.3 },
                Step(name: "replay at 7.3 s, nose up again", isReady: wait(1.5)) { _ in },
                Step(name: "done", isReady: wait(14)) { _ in }
            ]
        case "ghosts":
            // Three players passing the device round. Blue throws hands-off
            // at the best balance; Green nose-heavy, racing Blue's ghost;
            // Purple with a few stick moves, racing both. Purple's end card
            // is the end of round 1, with a winner.
            let flown = { (t: Double) in { (d: DemoDirector) -> Bool in (d.model?.scene.simTime ?? 0) >= t } }
            let standings = { (d: DemoDirector) -> Void in
                guard let m = d.model else { return }
                for p in m.match.players {
                    NSLog("FLDemo %@ best %.0f m", p.colour.name as NSString, p.best?.distance ?? -1)
                }
                NSLog("FLDemo leaders %@", m.match.leaders.map { m.colourName(of: $0) }.joined(separator: ", ") as NSString)
                NSLog("FLDemo round winners %@", m.roundWinners.map { m.colourName(of: $0) }.joined(separator: ", ") as NSString)
                // A group game leaves the one-player best alone; the demo
                // started with none.
                NSLog("FLDemo one-player best after group game: %@",
                      (m.bestDistance.map { String(format: "%.0f m", $0) } ?? "none") as NSString)
            }
            let nextTurn = { (cg: Double) in { (d: DemoDirector) -> Void in
                d.model?.plan()
                d.model?.ballast = cg
            } }
            return [
                Step(name: "", isReady: wait(1.5)) { d in
                    d.model?.setPlayerCount(3)
                    d.model?.showingPlayers = true
                },
                Step(name: "players: three picked", isReady: wait(1.5)) { _ in },
                Step(name: "", isReady: waitForShot(4)) { $0.model?.showingPlayers = false },
                Step(name: "plan: Blue's turn", isReady: wait(1.5)) { _ in },
                Step(name: "Blue throws", isReady: waitForShot(4)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "end card, Blue", isReady: afterEnd(2.5), action: standings),
                Step(name: "", isReady: afterEnd(16), action: nextTurn(GameModel.startingBallast)),
                Step(name: "plan: Green's turn, Blue's ghost", isReady: wait(1.5)) { _ in },
                Step(name: "Green throws", isReady: waitForShot(4)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "flying with Blue's ghost", isReady: flown(10)) { $0.model?.scene.demoHold = 12 },
                Step(name: "end card, Green", isReady: afterEnd(2.5), action: standings),
                Step(name: "", isReady: afterEnd(16)) { d in
                    // Purple has a plane of their own: big wings, in purple.
                    nextTurn(Catalog.ballastSweetSpot)(d)
                    d.model?.plane = Plane(name: "Purple Jet", build: PlaneBuild(wing: .large),
                                           bodyPaint: .purple, wingPaint: .white)
                },
                Step(name: "", isReady: { d in d.sinceLastStep >= 1.5 && !(d.model?.checkingBands ?? true) }) { d in
                    guard let m = d.model else { return }
                    m.ballast = HandsOff.middleOfSteady(m.bands) ?? Catalog.ballastSweetSpot
                },
                Step(name: "plan: Purple's turn, two ghosts", isReady: wait(1.5)) { _ in },
                Step(name: "Purple throws", isReady: waitForShot(4)) { $0.model?.launch(autopilot: gentle) },
                Step(name: "flying with two ghosts", isReady: flown(14)) { $0.model?.scene.demoHold = 12 },
                Step(name: "end card, round winner", isReady: afterEnd(2.5), action: standings),
                Step(name: "done", isReady: afterEnd(16)) { _ in }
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
                Step(name: "launch push", isReady: wait(1.5)) { d in
                    // Same glider, other paint, to show the paint on the pieces.
                    d.model?.plane.bodyPaint = .teal
                    d.model?.plane.wingPaint = .yellow
                    d.model?.launch(autopilot: pushIn)
                },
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
        case "duo":
            // The iPhone Duo stand-in (DuoStandIn): the hangar and parts on
            // each screen, a flight folded and unfolded part way through, a
            // replay folded part way through, and Split View. After each fold
            // it writes whether the same flight or replay kept going.
            let flown = { (t: Double) in { (d: DemoDirector) -> Bool in (d.model?.scene.simTime ?? 0) >= t } }
            let to = { (posture: DuoStandIn.Posture) in
                { (d: DemoDirector) -> Void in DuoStandIn.shared?.posture = posture }
            }
            let hold = { (d: DemoDirector) -> Void in d.model?.scene.demoHold = 8 }
            let fold = { (posture: DuoStandIn.Posture) in
                { (d: DemoDirector) -> Void in
                    d.markBeforeFold()
                    DuoStandIn.shared?.posture = posture
                }
            }
            return [
                Step(name: "planning, outer screen upright", isReady: wait(2.5)) { _ in },
                Step(name: "", isReady: waitForShot(2)) { $0.model?.showingBuilder = true },
                Step(name: "parts picker, outer screen upright", isReady: wait(1.2)) { _ in },
                Step(name: "", isReady: waitForShot(2), action: to(.innerUpright)),
                Step(name: "unfolded, parts picker on the inner screen", isReady: wait(1.2)) { _ in },
                Step(name: "", isReady: waitForShot(2)) { d in
                    d.model?.showingBuilder = false
                    to(.innerUpright)(d)
                },
                Step(name: "planning, inner screen upright", isReady: wait(1.2)) { _ in },
                Step(name: "", isReady: waitForShot(2), action: to(.innerSideways)),
                Step(name: "planning, inner screen sideways", isReady: wait(1.2)) { _ in },
                Step(name: "", isReady: waitForShot(2), action: to(.outerSideways)),
                Step(name: "planning, outer screen sideways", isReady: wait(1.2)) { _ in },
                Step(name: "launch gentle on the inner screen sideways", isReady: waitForShot(2)) { d in
                    to(.innerSideways)(d)
                    d.model?.launch(autopilot: gentle)
                },
                Step(name: "flying, inner screen sideways", isReady: flown(3), action: hold),
                Step(name: "", isReady: flown(5), action: fold(.outerUpright)),
                Step(name: "folded mid-flight, outer screen upright", isReady: flown(6.5)) { d in
                    d.checkSameFlight()
                    hold(d)
                },
                Step(name: "", isReady: flown(9), action: fold(.innerUpright)),
                Step(name: "unfolded mid-flight, inner screen upright", isReady: flown(10.5)) { d in
                    d.checkSameFlight()
                    hold(d)
                },
                Step(name: "", isReady: flown(13), action: fold(.outerSideways)),
                Step(name: "folded mid-flight, outer screen sideways", isReady: flown(14.5)) { d in
                    d.checkSameFlight()
                    hold(d)
                },
                Step(name: "", isReady: flown(16), action: to(.innerUpright)),
                Step(name: "landed, inner screen upright", isReady: afterEnd(1.5)) { _ in },
                Step(name: "", isReady: waitForShot(2), action: to(.outerUpright)),
                Step(name: "end card, folded, outer screen upright", isReady: wait(1.2)) { _ in },
                Step(name: "replay from 3 s on the outer screen", isReady: waitForShot(2)) { d in
                    d.model?.openReplay()
                    d.model?.replayTime = 3
                },
                Step(name: "", isReady: { d in (d.model?.replayTime ?? 0) >= 4 }, action: fold(.innerSideways)),
                Step(name: "unfolded mid-replay, inner screen sideways", isReady: wait(1.2)) { d in
                    d.checkSameReplay()
                    d.model?.isReplayPlaying = false
                },
                Step(name: "", isReady: waitForShot(2), action: to(.innerSplit)),
                Step(name: "replay in Split View, half the inner screen", isReady: wait(1.2)) { _ in },
                Step(name: "", isReady: waitForShot(2)) { $0.model?.closeReplay() },
                Step(name: "end card in Split View", isReady: wait(1.2)) { _ in },
                Step(name: "", isReady: waitForShot(2)) { $0.model?.plan() },
                Step(name: "planning in Split View", isReady: wait(1.5)) { _ in },
                Step(name: "done", isReady: waitForShot(2)) { _ in }
            ]
        case "missions":
            // The strip: the starting glider, nose-heavy, pushed down for
            // six seconds and flared, lands near the far end (Python
            // reference: 255 m, gentle). Then two bomb runs at the best
            // balance, hands off. Let go at 137 m the bomb lands about 19 ft
            // past the shed and blows its roof off; at 131 m it lands on it
            // (Python reference). Then the direct hit's replay.
            let past = { (x: Double) in { (d: DemoDirector) -> Bool in (d.model?.scene.state.x ?? 0) >= x } }
            let boom = { (t: Double) in { (d: DemoDirector) -> Bool in
                guard let scene = d.model?.scene, scene.bombExploded else { return false }
                return scene.sinceBoom >= t
            } }
            let log = { (d: DemoDirector) -> Void in
                guard let m = d.model, let hit = m.scene.bombImpact, let from = m.scene.bombReleaseX else { return }
                NSLog("FLDemo bomb let go at %.1f m, went off at %.1f m (%.1f m up), %d stars: %@",
                      from, hit.x, hit.y, m.lastStars, m.missionResult as NSString)
            }
            return [
                Step(name: "strip mission", isReady: wait(1.5)) { d in
                    d.model?.ballast = GameModel.startingBallast
                    d.model?.mission = .strip
                },
                Step(name: "push down for the strip", isReady: wait(4)) {
                    $0.model?.launch(autopilot: Autopilot([(1, 7, -0.35), (7, 60, 0.3)]))
                },
                Step(name: "strip end card", isReady: afterEnd(1.5)) { _ in },
                Step(name: "bomb run", isReady: afterEnd(6)) { d in
                    d.model?.plan()
                    d.model?.ballast = Catalog.ballastSweetSpot
                    d.model?.mission = .drop
                },
                Step(name: "throw with the bomb", isReady: wait(4)) {
                    $0.model?.launch(autopilot: Autopilot([]))
                },
                Step(name: "let go late", isReady: past(137)) { $0.model?.dropBomb() },
                Step(name: "bomb falling", isReady: wait(0.8)) { d in d.model?.scene.demoHold = 6 },
                Step(name: "bang near the shed", isReady: boom(0.6)) { d in d.model?.scene.demoHold = 6 },
                Step(name: "near miss end card", isReady: afterEnd(1.5)) { d in log(d) },
                Step(name: "bomb run again", isReady: afterEnd(6)) { $0.model?.plan() },
                Step(name: "throw again", isReady: wait(3)) {
                    $0.model?.launch(autopilot: Autopilot([]))
                },
                Step(name: "let go early", isReady: past(131)) { $0.model?.dropBomb() },
                Step(name: "direct hit", isReady: boom(0.3)) { d in d.model?.scene.demoHold = 6 },
                Step(name: "shed flattened", isReady: boom(1.0)) { d in d.model?.scene.demoHold = 6 },
                Step(name: "direct hit end card", isReady: afterEnd(1.5)) { d in log(d) },
                Step(name: "replay the bomb falling", isReady: afterEnd(5)) { d in
                    guard let m = d.model else { return }
                    m.openReplay()
                    m.isReplayPlaying = false
                    m.replayTime = max(0, m.scene.recordingDuration - 0.6)
                },
                Step(name: "replay the bang", isReady: wait(8)) { d in
                    guard let m = d.model else { return }
                    m.replayTime = m.scene.recordingDuration + 0.5
                },
                Step(name: "done", isReady: wait(8)) { d in
                    d.model?.closeReplay()
                    d.model?.plan()
                    d.model?.mission = .distance
                }
            ]
        case "stages":
            // The bomb run's stages, all hands off at the best balance unless
            // said. Release points from the Python reference (Dec 20):
            // stage 1 at 131 m hits the big shed; a push down and a release
            // at 140 m, 7 m up, hits it but the blast (about 5 m off)
            // rattles the plane; a steeper push with no drop flies into the
            // shed. Stage 2 from the 50 m cliff at 121 m; stage 3 with a
            // 4 m/s tailwind at 107 m; stage 4 the truck at 225 m.
            // Wait for the end card's screenshot before moving on: on a busy
            // runner it can come in many seconds late.
            let afterEndShot = { (seconds: Double) in { (d: DemoDirector) -> Bool in
                afterEnd(seconds)(d) && (d.lastEventShot || d.sinceLastStep >= longestShotWait)
            } }
            let past = { (x: Double) in { (d: DemoDirector) -> Bool in (d.model?.scene.state.x ?? 0) >= x } }
            let boom = { (t: Double) in { (d: DemoDirector) -> Bool in
                guard let scene = d.model?.scene, scene.bombExploded else { return false }
                return scene.sinceBoom >= t
            } }
            let log = { (d: DemoDirector) -> Void in
                guard let m = d.model else { return }
                let s = m.scene
                NSLog("FLDemo stage %d: let go at %.1f m (%.1f m up), went off at %.1f m (%.1f m up), target at %.1f m, blast %@, into target %@, %d stars: %@ | %@ | %@",
                      m.bombStage, s.bombReleaseX ?? -1, s.bombReleaseHeight ?? -1,
                      s.bombImpact?.x ?? -1, s.bombImpact?.y ?? -1, s.boomTargetX ?? -1,
                      "\(s.blastEffect)" as NSString, s.crashedIntoTarget ? "yes" : "no", m.lastStars,
                      m.missionResult as NSString, m.missionDetail as NSString, m.missionNote as NSString)
            }
            let fly = { (stage: Int, title: String, pilot: Autopilot, dropAt: Double?) -> [Step] in
                var steps: [Step] = [
                    Step(name: "stage \(stage) \(title) planning", isReady: afterEndShot(5)) { d in
                        d.model?.plan()
                        d.model?.bombStage = stage
                        if stage == 3 { d.model?.setWind(tailwind: true) }
                    },
                    Step(name: "", isReady: waitForShot(3)) { $0.model?.launch(autopilot: pilot) }
                ]
                if stage == 3 {
                    // A headwind, then a trip to Fly far and back: the
                    // rebuilt windsocks must still point into his face.
                    steps.insert(Step(name: "stage 3 headwind after a goal switch", isReady: waitForShot(3)) { d in
                        d.model?.setWind(tailwind: false)
                        d.model?.mission = .distance
                        d.model?.mission = .drop
                    }, at: 1)
                    steps.insert(Step(name: "stage 3 tailwind again", isReady: waitForShot(3)) { d in
                        d.model?.setWind(tailwind: true)
                    }, at: 2)
                }
                if let x = dropAt {
                    // A moment before the drop: the aiming view, held for
                    // its screenshot.
                    steps.append(Step(name: "stage \(stage) lining up", isReady: past(x - 4)) { d in
                        d.model?.scene.demoHold = 5
                    })
                    steps.append(Step(name: "stage \(stage) let go", isReady: past(x)) { $0.model?.dropBomb() })
                    steps.append(Step(name: "stage \(stage) bomb falling", isReady: wait(0.9)) { d in
                        d.model?.scene.demoHold = 6
                    })
                }
                steps.append(Step(name: "stage \(stage) \(title) bang", isReady: boom(0.5)) { d in
                    d.model?.scene.demoHold = 6
                })
                steps.append(Step(name: "stage \(stage) \(title) end card", isReady: afterEnd(1.5)) { d in log(d) })
                return steps
            }
            var steps = [
                Step(name: "stage 1 only, the rest locked", isReady: wait(1.5)) { d in
                    d.model?.mission = .drop
                    d.model?.bombStage = 1
                },
                Step(name: "", isReady: waitForShot(3)) { $0.model?.launch(autopilot: Autopilot([])) },
                Step(name: "stage 1 let go", isReady: past(131)) { $0.model?.dropBomb() },
                Step(name: "stage 1 direct hit", isReady: boom(0.5)) { d in d.model?.scene.demoHold = 6 },
                Step(name: "stage 1 end card, stage 2 open", isReady: afterEnd(1.5)) { d in log(d) },
                Step(name: "stage 2 open on the planning screen", isReady: afterEndShot(5)) { $0.model?.plan() },
                Step(name: "", isReady: waitForShot(3)) { d in
                    d.model?.launch(autopilot: Autopilot([(2, 7, -0.5), (7, 60, 0.6)]))
                },
                Step(name: "stage 1 flew into the shed", isReady: boom(0.4)) { d in d.model?.scene.demoHold = 6 },
                Step(name: "stage 1 flew into the shed end card", isReady: afterEnd(1.5)) { d in log(d) },
                Step(name: "", isReady: afterEndShot(5)) { $0.model?.plan() },
                Step(name: "", isReady: wait(2)) { d in
                    d.model?.launch(autopilot: Autopilot([(3, 7, -0.5), (7, 60, 0.6)]))
                },
                Step(name: "stage 1 let go low", isReady: past(140)) { $0.model?.dropBomb() },
                Step(name: "stage 1 blast rattles the plane", isReady: boom(0.3)) { d in d.model?.scene.demoHold = 6 },
                Step(name: "stage 1 rattled end card", isReady: afterEnd(1.5)) { d in log(d) }
            ]
            steps += fly(2, "high cliff", Autopilot([]), 121)
            steps += fly(3, "tailwind", Autopilot([]), 107)
            steps += fly(4, "truck", Autopilot([]), 225)
            steps.append(Step(name: "truck replay, the bang", isReady: afterEndShot(5)) { d in
                guard let m = d.model else { return }
                m.openReplay()
                m.isReplayPlaying = false
                m.replayTime = m.scene.recordingDuration + 0.9
            })
            steps.append(Step(name: "done", isReady: wait(8)) { d in
                d.model?.closeReplay()
                d.model?.plan()
            })
            return steps
        default:
            return [
                Step(name: "launch stall", isReady: wait(1.5)) { $0.model?.launch(autopilot: stall) },
                Step(name: "done", isReady: afterEnd(3)) { _ in }
            ]
        }
    }

    // MARK: - Output

    /// Whether ci/demo.sh has screenshotted the latest event. Outside CI
    /// nothing writes the file, so steps fall back to their own timing plus
    /// `longestShotWait`.
    private var lastEventShot: Bool {
        guard let text = try? String(contentsOf: shotsURL, encoding: .utf8) else { return false }
        return text.split(separator: "\n").count >= eventsWritten
    }

    static let longestShotWait = 90.0

    /// Ready `seconds` after the last step, and once the screenshot of the
    /// last event is in (or after `longestShotWait`).
    private static func waitForShot(_ seconds: Double) -> (DemoDirector) -> Bool {
        { d in d.sinceLastStep >= seconds && (d.lastEventShot || d.sinceLastStep >= longestShotWait) }
    }

    // MARK: - Folds (the Duo stand-in)

    private var foldMark: (flight: Int, time: Double)?

    /// Notes which flight is going and how far it has got, or how far the
    /// replay has got, just before a fold.
    private func markBeforeFold() {
        guard let model else { return }
        let time = model.phase == .replay ? model.replayTime : model.scene.simTime
        foldMark = (model.flightCount, time)
    }

    /// After a fold mid-flight: still the same flight, still going, and
    /// further on than before. ci checks for "BROKEN".
    private func checkSameFlight() {
        guard let model, let mark = foldMark else { return }
        let time = model.scene.simTime
        let ok = model.flightCount == mark.flight && model.phase == .flying && time > mark.time
        write(String(format: "%@ flight %d went from %.2f s to %.2f s across the fold",
                     ok ? "kept going:" : "BROKEN:", model.flightCount, mark.time, time))
    }

    /// After a fold mid-replay: still the replay of the same flight, and
    /// further on than before.
    private func checkSameReplay() {
        guard let model, let mark = foldMark else { return }
        let ok = model.flightCount == mark.flight && model.phase == .replay && model.replayTime > mark.time
        write(String(format: "%@ replay of flight %d went from %.2f s to %.2f s across the fold",
                     ok ? "kept going:" : "BROKEN:", model.flightCount, mark.time, model.replayTime))
    }

    private func write(_ line: String) {
        eventsWritten += 1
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
