import SpriteKit
import UIKit
import FlightCore

/// The flight. Runs `Simulator` on a fixed 1/120 s step driven by the display
/// clock and draws the glider in side view with the world scrolling past.
@MainActor
final class FlightScene: SKScene {
    static let launchAltitude = 30.0     // m, top of the cliff
    static let launchSpeed = 11.0        // m/s, a firm level throw
    static let fixedStep = 1.0 / 120.0   // s
    static let maxFlightTime = 180.0     // s

    weak var model: GameModel?

    // Simulation
    /// Rebuilt when he slides the ballast (M4); fixed for the length of a
    /// flight and its replay.
    private(set) var airframe = Catalog.referenceGlider(centreOfGravityX: GameModel.startingBallast)
    private(set) lazy var simulator = Simulator(airframe: airframe)
    private(set) var state = FlightState.launched(
        from: 0, FlightScene.launchAltitude, speed: FlightScene.launchSpeed, angle: 0)
    private(set) var lastFrame: SimulationFrame?
    private(set) var simTime = 0.0
    private(set) var isRunning = false
    private var accumulator = 0.0
    private var stepCount = 0
    /// Every step of the current flight. The replay plays this back.
    private(set) var recording: [RecordedFrame] = []
    private(set) var isReplaying = false
    private var lastUpdateTime: TimeInterval?

    // Input
    private var autopilot: Autopilot?
    private var touchStartY: CGFloat?
    private var touchStick = 0.0
    private(set) var stick = 0.0
    private(set) var elevator = 0.0

    // Nodes
    private let cameraNode = SKCameraNode()
    /// Child of the camera, for screen-space things (sky, HUD). A camera's
    /// children are drawn in its viewport, so its zoom doesn't reach them.
    private let screenNode = SKNode()
    private let sky = SKSpriteNode()
    private let hud = HUDNode()
    private let scenery = SceneryNode()
    private let trail = SKShapeNode()
    /// The glider's shadow on the ground, straight below it. Dark and wide
    /// near the ground, small and faint high up, so he can read his height
    /// off the grass without looking at a meter.
    private let shadow = SKShapeNode(ellipseOf: CGSize(width: Units.points(1.1), height: Units.points(0.16)))
    private var trailPoints: [CGPoint] = []
    private lazy var aircraft = AircraftNode(airframe: airframe)
    private lazy var replayOverlay = ReplayOverlayNode(airframe: airframe)
    private let flightPath = SKNode()
    private var isSetUp = false

    // Hard-crash breakup. Visual only: the flight ends at touchdown either way.
    private let debris = DebrisNode()
    /// The glider broke into pieces at the end of this flight.
    private(set) var brokeUp = false
    /// Seconds since the impact, in the live view.
    private var sinceImpact = 0.0
    /// How far the replay camera pulls back once the pieces fly, as a
    /// multiple of the replay zoom, so they all stay in view.
    static let debrisReplayPullBack: CGFloat = 2
    /// In the live view the camera moves in on the wreck, so the pieces are
    /// big enough to see behind the Crashed card.
    static let debrisLiveZoom: CGFloat = 0.6

    // Live camera. High up the camera pulls back so the ground, the trees and
    // the house stay in view under the glider and its height reads against
    // things of a known size. It never pulls back so far that the glider is
    // too small to see its pitch: at 4 the 1 m glider is 25 points.
    static let maxLiveZoom: CGFloat = 4.0
    /// Seconds for the live zoom to settle; slow enough not to swim.
    static let liveZoomLag = 0.9
    /// Where the glider sits when the camera is pulled back: this fraction of
    /// the screen height above the centre, leaving most of the screen for
    /// the ground below it.
    static let liveHighOffset: CGFloat = 0.3
    private(set) var liveZoom: CGFloat = 1
    /// Launch waits for the camera to come in from the planning view.
    private var pendingStart = false
    static let launchZoomDuration = 0.7

    // Planning (M3): the whole course in view, true scale, and his
    // prediction drawn on it with a finger.
    /// What the planning view shows, in metres: from just behind the cliff to
    /// past the longest hands-off glide (378 m), up to above the cliff top.
    static let planMinX = -12.0
    static let planMaxX = 420.0
    static let planMaxY = 42.0
    /// Points kept clear under the planning view for the Throw button.
    /// Screen points under the ground line kept for the hangar panel and
    /// the Throw button; ContentView reports their height.
    var planBottomReserve: CGFloat {
        guard let panel = planningPanelFrame else { return 150 }
        return max(60, size.height - safeInsets.bottom - panel.minY + 10)
    }
    /// The hangar panel and Throw button, in view coordinates.
    var planningPanelFrame: CGRect?
    static let guessColour = SKColor(red: 1.0, green: 0.55, blue: 0.10, alpha: 1)
    private let planNode = SKNode()
    private let startMarker = SKShapeNode(circleOfRadius: 10)
    private let ruler = SKNode()
    private let predictionLine = SKShapeNode()
    private let ghostLine = SKShapeNode()
    /// Replay: from the glider to his guess at the same distance.
    private let gapLine = SKShapeNode()
    private let guessDot = SKShapeNode(circleOfRadius: 10)
    private var draft: PredictedPath?
    private var drawnPlanZoom: CGFloat = 0
    var isPlanning: Bool { model?.phase == .ready }
    private var zoomAtImpact: CGFloat = 1
    private var frameDT = 0.0

    // Stall speed of the wing, for the speed meter's warning band.
    private lazy var stallSpeed: Double = {
        guard let wing = airframe.panels.first(where: { $0.role == .wing }) else { return 0 }
        let clMax = wing.liftSlope * wing.stallAngle
        return (2 * airframe.wingLoading / (Physics.airDensity * clMax)).squareRoot()
    }()

    // Screen layout. The scene draws under the camera cutout and the home
    // indicator; the meters stay inside the safe area and out from under the
    // SwiftUI cards and bars, whose frames ContentView reports here (view
    // coordinates, origin top left).
    var safeInsets: UIEdgeInsets = .zero {
        didSet { if safeInsets != oldValue { relayout() } }
    }
    var endCardFrame: CGRect? {
        didSet { if endCardFrame != oldValue { relayout() } }
    }
    var legendFrame: CGRect? {
        didSet { if legendFrame != oldValue { relayout() } }
    }
    /// The replay bar's height from the bottom of the screen, the last time
    /// it was on screen.
    private var lastReplayBarHeight: CGFloat?
    var replayBarFrame: CGRect? {
        didSet {
            if let frame = replayBarFrame { lastReplayBarHeight = size.height - frame.minY }
            if replayBarFrame != oldValue { relayout() }
        }
    }

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = SKColor(red: 0.55, green: 0.78, blue: 0.95, alpha: 1)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    // MARK: - Setup

    override func didMove(to view: SKView) {
        guard !isSetUp else { return }
        isSetUp = true
        view.isMultipleTouchEnabled = false

        addChild(cameraNode)
        camera = cameraNode
        cameraNode.addChild(screenNode)

        sky.zPosition = -100
        screenNode.addChild(sky)
        hud.zPosition = 100
        screenNode.addChild(hud)

        scenery.zPosition = -10
        addChild(scenery)
        addChild(SceneryNode.makeCliff(top: Self.launchAltitude))
        addChild(SceneryNode.makeLandmarks())

        shadow.fillColor = SKColor(red: 0.10, green: 0.22, blue: 0.08, alpha: 1)
        shadow.strokeColor = .clear
        shadow.zPosition = 3
        addChild(shadow)

        trail.strokeColor = SKColor(white: 1, alpha: 0.55)
        trail.lineWidth = 2
        trail.lineCap = .round
        trail.zPosition = 5
        addChild(trail)

        aircraft.zPosition = 10
        addChild(aircraft)
        debris.zPosition = 10
        addChild(debris)

        ghostLine.strokeColor = SKColor(white: 1, alpha: 0.6)
        ghostLine.lineCap = .round
        ghostLine.zPosition = 6
        planNode.addChild(ghostLine)
        startMarker.fillColor = Self.guessColour.withAlphaComponent(0.35)
        startMarker.strokeColor = Self.guessColour
        startMarker.position = Units.point(x: 0, y: Self.launchAltitude)
        startMarker.zPosition = 9
        planNode.addChild(startMarker)
        ruler.zPosition = 4
        planNode.addChild(ruler)
        planNode.isHidden = true
        addChild(planNode)

        predictionLine.strokeColor = Self.guessColour
        predictionLine.lineCap = .round
        predictionLine.lineJoin = .round
        predictionLine.zPosition = 7
        predictionLine.isHidden = true
        addChild(predictionLine)
        gapLine.zPosition = 19
        gapLine.isHidden = true
        addChild(gapLine)
        guessDot.fillColor = Self.guessColour
        guessDot.strokeColor = .white
        guessDot.zPosition = 19
        guessDot.isHidden = true
        addChild(guessDot)

        flightPath.zPosition = 6
        flightPath.isHidden = true
        addChild(flightPath)
        replayOverlay.zPosition = 20
        replayOverlay.isHidden = true
        addChild(replayOverlay)

        hud.configure(maxAltitude: Self.launchAltitude + 8, maxSpeed: 22, stallSpeed: stallSpeed)
        layoutScreen()
        resetToLaunch()
        if isPlanning { enterPlanning() }
        render()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if isSetUp {
            layoutScreen()
            if !isRunning && !isReplaying && lastFrame == nil { snapLiveZoom() }
        }
    }

    private func layoutScreen() {
        sky.texture = SKTexture(image: Self.skyImage(size: size))
        sky.size = size
        relayout()
    }

    /// Everything that depends on the safe area or the overlays.
    private func relayout() {
        guard isSetUp else { return }
        let obstacles = [endCardFrame, legendFrame, replayBarFrame].compactMap { $0 }
        hud.layout(in: size, safe: safeInsets, avoiding: obstacles)
        if isReplaying {
            replayOverlay.zoom = replayZoom
            buildFlightPath()
        }
    }

    private static func skyImage(size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: max(size.height, 4)), format: format)
        return renderer.image { ctx in
            let colors = [
                UIColor(red: 0.30, green: 0.58, blue: 0.90, alpha: 1).cgColor,
                UIColor(red: 0.72, green: 0.87, blue: 0.98, alpha: 1).cgColor
            ] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.cgContext.drawLinearGradient(
                gradient, start: .zero, end: CGPoint(x: 0, y: max(size.height, 4)), options: [])
        }
    }

    // MARK: - Flight lifecycle

    func launch(autopilot: Autopilot?) {
        exitReplay()
        self.autopilot = autopilot
        let fromScale = cameraNode.xScale
        let fromPosition = cameraNode.position
        let wasPlanning = !planNode.isHidden
        resetToLaunch()
        leavePlanning()
        guard wasPlanning, fromScale > liveZoom * 1.05 else {
            isRunning = true
            return
        }
        // Fly the camera in from the whole-course view to the glider, then
        // let it go.
        cameraNode.setScale(fromScale)
        cameraNode.position = fromPosition
        let target = cameraTarget(for: Units.point(x: state.x, y: state.y), scale: liveZoom)
        let move = SKAction.group([
            .scale(to: liveZoom, duration: Self.launchZoomDuration),
            .move(to: target, duration: Self.launchZoomDuration)
        ])
        move.timingMode = .easeInEaseOut
        cameraNode.run(move)
        pendingStart = true
    }

    // MARK: - Planning

    /// The planning screen: whole course in view, his last prediction and
    /// last flight drawn on it, ready for a new line or a throw.
    func enterPlanning() {
        exitReplay()
        isRunning = false
        pendingStart = false
        cameraNode.removeAllActions()
        resetToLaunch()
        trail.path = nil
        drawnPlanZoom = 0
        planNode.isHidden = false
        predictionLine.isHidden = false
        hud.isHidden = true
    }

    /// Moves the centre of gravity, on the planning screen only: rebuilds the
    /// airframe, the simulator and the drawings that are built from it.
    func setBallast(centreOfGravityX cg: Double) {
        guard !isRunning, !isReplaying, cg != airframe.centreOfGravityX else { return }
        airframe = Catalog.referenceGlider(centreOfGravityX: cg)
        simulator = Simulator(airframe: airframe)
        guard isSetUp else { return }
        let oldAircraft = aircraft
        aircraft = AircraftNode(airframe: airframe)
        aircraft.zPosition = oldAircraft.zPosition
        aircraft.position = oldAircraft.position
        aircraft.zRotation = oldAircraft.zRotation
        oldAircraft.parent?.addChild(aircraft)
        oldAircraft.removeFromParent()
        let oldOverlay = replayOverlay
        replayOverlay = ReplayOverlayNode(airframe: airframe)
        replayOverlay.zPosition = oldOverlay.zPosition
        replayOverlay.isHidden = true
        oldOverlay.parent?.addChild(replayOverlay)
        oldOverlay.removeFromParent()
    }

    private func leavePlanning() {
        draft = nil
        planNode.isHidden = true
        predictionLine.isHidden = true
        hud.isHidden = false
    }

    /// Fits the course into the safe area above the Throw button.
    var planningZoom: CGFloat {
        let width = max(size.width - safeInsets.left - safeInsets.right - 24, 1)
        let height = max(size.height - safeInsets.top - safeInsets.bottom - planBottomReserve - 60, 1)
        return max(Units.points(Self.planMaxX - Self.planMinX) / width,
                   Units.points(Self.planMaxY) / height)
    }

    private func placePlanningCamera() {
        let zoom = planningZoom
        cameraNode.setScale(zoom)
        // Ground line just above the reserve for the Throw button.
        let groundFromBottom = safeInsets.bottom + planBottomReserve
        let midX = (Self.planMinX + Self.planMaxX) / 2
        let safeShift = (safeInsets.left - safeInsets.right) / 2 * zoom
        cameraNode.position = CGPoint(x: Units.points(midX) - safeShift,
                                      y: (size.height / 2 - groundFromBottom) * zoom)
        if zoom != drawnPlanZoom { redrawPlanning(zoom: zoom) }
        let halfWidth = Units.metres(size.width * 0.5 * zoom)
        let cx = Units.metres(cameraNode.position.x)
        scenery.update(visibleFrom: cx - halfWidth, to: cx + halfWidth)
    }

    /// Line widths and markers are sized in screen points, so they are
    /// redrawn whenever the planning zoom changes.
    private func redrawPlanning(zoom: CGFloat) {
        drawnPlanZoom = zoom
        startMarker.setScale(1.1 * zoom)
        startMarker.lineWidth = 2.5 / 1.1

        ruler.removeAllChildren()
        // A tick every 50 m along the ground, taller every 100 m, so the
        // distance he guesses is something he can measure.
        var x = 50.0
        while x <= Self.planMaxX {
            let major = Int(x) % 100 == 0
            let tick = SKSpriteNode(color: SKColor(red: 0.85, green: 0.20, blue: 0.15, alpha: 1),
                                    size: CGSize(width: 3 * zoom, height: (major ? 18 : 10) * zoom))
            tick.anchorPoint = CGPoint(x: 0.5, y: 0)
            tick.position = Units.point(x: x, y: 0)
            ruler.addChild(tick)
            x += 50
        }

        if let ghost = model?.lastFlownPath, ghost.count > 1 {
            let path = CGMutablePath()
            path.addLines(between: ghost.map { Units.point(x: $0.x, y: $0.y) })
            ghostLine.path = path.copy(dashingWithPhase: 0, lengths: [2 * zoom, 7 * zoom])
            ghostLine.lineWidth = 3 * zoom
        } else {
            ghostLine.path = nil
        }
        drawPrediction(draft ?? model?.prediction, zoom: zoom)
    }

    private func drawPrediction(_ prediction: PredictedPath?, zoom: CGFloat) {
        guard let prediction, prediction.points.count > 1 else {
            predictionLine.path = nil
            return
        }
        let path = CGMutablePath()
        path.addLines(between: prediction.points.map { Units.point(x: $0.x, y: $0.y) })
        predictionLine.path = path.copy(dashingWithPhase: 0, lengths: [16 * zoom, 9 * zoom])
        predictionLine.lineWidth = 5 * zoom
    }

    private func worldPoint(of touch: UITouch) -> PathPoint {
        let p = touch.location(in: self)
        return PathPoint(x: Units.metres(p.x), y: Units.metres(p.y))
    }

    /// The flight so far, in metres, for scoring and for next time's ghost.
    func flownPath() -> [PathPoint] {
        var path = [PathPoint(x: 0, y: Self.launchAltitude)]
        for (i, r) in recording.enumerated() where i % 6 == 0 || i == recording.count - 1 {
            path.append(PathPoint(x: r.frame.state.x, y: max(r.frame.state.y, 0)))
        }
        return path
    }

    private func resetToLaunch() {
        state = FlightState.launched(from: 0, Self.launchAltitude, speed: Self.launchSpeed, angle: 0)
        lastFrame = nil
        simTime = 0
        accumulator = 0
        stepCount = 0
        recording.removeAll(keepingCapacity: true)
        elevator = 0
        stick = 0
        touchStick = 0
        touchStartY = nil
        trailPoints.removeAll()
        trail.path = nil
        aircraft.clearCrash()
        debris.clear()
        brokeUp = false
        sinceImpact = 0
        aircraft.isHidden = false
        snapLiveZoom()
    }

    /// How far the live camera wants to pull back at this height: enough that
    /// the ground stays on screen below the glider, up to `maxLiveZoom`.
    func targetLiveZoom(altitude: Double) -> CGFloat {
        let usable = max(size.height - safeInsets.top - safeInsets.bottom, 1)
        // Glider at `liveRaise` above centre, ground 2 m clear of the
        // bottom edge of the safe area.
        let needed = Units.points(max(altitude, 0) + 2) / (usable * (0.5 + liveRaise))
        return min(Self.maxLiveZoom, max(1, needed))
    }

    private func snapLiveZoom() {
        liveZoom = targetLiveZoom(altitude: state.y)
        cameraNode.setScale(liveZoom)
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdateTime.map { min(max(currentTime - $0, 0), 1.0 / 15.0) } ?? 0
        lastUpdateTime = currentTime
        frameDT = dt

        model?.demo?.tick(dt)
        if demoHold > 0 {
            // CI only: the simulator's screenshots run seconds behind while
            // it records video, so the demo freezes the flight on a moment
            // until the screenshot has caught it.
            demoHold -= dt
            render()
            return
        }
        if brokeUp && !isReplaying {
            sinceImpact += dt
        }
        if pendingStart && !cameraNode.hasActions() {
            pendingStart = false
            isRunning = true
        }
        if isReplaying {
            advanceReplay(by: dt)
        } else if isRunning {
            advance(by: dt)
        }
        render()
    }

    /// Seconds left to hold the flight still for a CI screenshot.
    var demoHold = 0.0

    private func advance(by dt: Double) {
        accumulator += dt
        while accumulator >= Self.fixedStep && isRunning {
            accumulator -= Self.fixedStep

            stick = autopilot?.stick(at: simTime) ?? touchStick
            let target = PitchControl.elevator(forStick: stick)
            elevator += (target - elevator) * min(1, Self.fixedStep / PitchControl.servoTimeConstant)

            let frame = simulator.step(state, dt: Self.fixedStep, elevator: elevator)
            simTime += Self.fixedStep
            stepCount += 1
            state = frame.state
            lastFrame = frame
            recording.append(RecordedFrame(time: simTime, frame: frame, stick: stick, elevator: elevator))

            if stepCount % 4 == 0 { appendTrail() }
            if state.y <= 0 {
                touchDown()
            } else if simTime >= Self.maxFlightTime {
                endFlight(.landed)
            }
        }
    }

    private func touchDown() {
        let sink = -state.velocityY
        var pitch = state.pitch.truncatingRemainder(dividingBy: 2 * .pi)
        if pitch > .pi { pitch -= 2 * .pi }
        if pitch < -.pi { pitch += 2 * .pi }
        let gentle = sink < 2.5 && abs(pitch) < 20 * .pi / 180 && state.speed < 16
        if !gentle {
            aircraft.runCrashPuff()
            if sink >= DebrisNode.breakupSinkRate { breakUp() }
        }
        endFlight(gentle ? .landed : .crashed)
    }

    /// Hard enough to break it: swap the glider for its pieces.
    private func breakUp() {
        let impact = DebrisNode.Impact(
            x: state.x, vx: state.velocityX, vy: state.velocityY,
            pitch: state.pitch, pitchRate: state.pitchRate)
        debris.breakApart(aircraft.breakupParts(), impact: impact)
        brokeUp = true
        sinceImpact = 0
        zoomAtImpact = liveZoom
    }

    private func endFlight(_ outcome: GameModel.Outcome) {
        isRunning = false
        touchStick = 0
        model?.flightEnded(outcome)
    }

    private func appendTrail() {
        trailPoints.append(Units.point(x: state.x, y: state.y))
        if trailPoints.count > 240 { trailPoints.removeFirst(trailPoints.count - 240) }
    }

    // MARK: - Rendering

    private func render() {
        if isPlanning && !planNode.isHidden {
            aircraft.position = Units.point(x: state.x, y: state.y)
            aircraft.zRotation = CGFloat(state.pitch)
            updateShadow(x: state.x, altitude: state.y, hidden: false)
            placePlanningCamera()
            return
        }
        let replayed = isReplaying ? replayFrame() : nil
        let shownState = replayed?.frame.state ?? state
        let shownDiagnostics = replayed?.frame.diagnostics ?? lastFrame?.diagnostics
        let shownElevator = replayed?.elevator ?? elevator
        let shownStick = replayed?.stick ?? stick

        let position = Units.point(x: shownState.x, y: max(shownState.y, 0))
        aircraft.position = position
        aircraft.zRotation = CGFloat(shownState.pitch)
        aircraft.update(elevator: shownElevator, diagnostics: shownDiagnostics)

        // After a breakup, show the pieces instead of the glider. In the
        // replay they follow the scrubber: whole before the impact, flying
        // apart after it, back together if he scrubs back.
        let debrisTime = isReplaying ? (model?.replayTime ?? 0) - recordingDuration : sinceImpact
        let showDebris = brokeUp && debrisTime >= 0
        aircraft.isHidden = showDebris
        debris.isHidden = !showDebris
        if showDebris { debris.show(at: debrisTime) }

        if let r = replayed {
            replayOverlay.update(state: r.frame.state, diagnostics: r.frame.diagnostics, elevator: r.elevator)
        }
        // The force arrows end with the flight; the pieces read better alone.
        replayOverlay.isHidden = !isReplaying || showDebris

        if isReplaying && !cameraNode.hasActions() {
            let pull = Self.smoothstep(showDebris ? debrisTime / 0.5 : 0)
            let zoom = replayZoom
            cameraNode.setScale(zoom + (zoom * Self.debrisReplayPullBack - zoom) * pull)
        } else if cameraNode.hasActions() {
            // Flying in from the planning view.
        } else if !isReplaying && showDebris {
            let pull = Self.smoothstep(debrisTime / 0.6)
            cameraNode.setScale(zoomAtImpact + (Self.debrisLiveZoom - zoomAtImpact) * pull)
        } else if !isReplaying {
            let target = targetLiveZoom(altitude: shownState.y)
            liveZoom += (target - liveZoom) * CGFloat(min(1, frameDT / Self.liveZoomLag))
            cameraNode.setScale(liveZoom)
        }
        if !cameraNode.hasActions() || isReplaying {
            followCamera(target: showDebris ? (debris.focus(at: debrisTime) ?? position) : position)
        } else {
            updateScenery()
        }
        updateGapMarker(state: shownState, hidden: !isReplaying || showDebris)

        updateShadow(x: shownState.x, altitude: max(shownState.y, 0), hidden: showDebris)
        trail.lineWidth = 2 * cameraNode.xScale

        if !isReplaying && trailPoints.count > 1 {
            let path = CGMutablePath()
            path.addLines(between: trailPoints + [position])
            trail.path = path
        }

        hud.update(altitude: max(shownState.y, 0), speed: shownState.speed, stick: shownStick)
    }

    /// In the replay, a line from the glider to where he guessed it would
    /// be at the same distance: short and green when he was close, long and
    /// red when he wasn't, so the gap is something he sees at every moment.
    private func updateGapMarker(state s: FlightState, hidden: Bool) {
        guard !hidden, let guess = model?.lastResult?.predicted else {
            gapLine.isHidden = true
            guessDot.isHidden = true
            return
        }
        let zoom = replayZoom
        let actual = Units.point(x: s.x, y: max(s.y, 0))
        let guessY = PathMath.height(of: guess, at: s.x)
        let guessed = Units.point(x: s.x, y: guessY)
        let miss = abs(guessY - max(s.y, 0))
        let path = CGMutablePath()
        path.move(to: actual)
        path.addLine(to: guessed)
        gapLine.path = path.copy(dashingWithPhase: 0, lengths: [6 * zoom, 5 * zoom])
        gapLine.lineWidth = 3 * zoom
        gapLine.strokeColor = ReplayOverlayNode.attachedGreen.mixed(
            with: ReplayOverlayNode.stallRed, amount: min(1, miss / 6))
        gapLine.isHidden = false
        guessDot.position = guessed
        guessDot.setScale(0.9 * zoom)
        guessDot.lineWidth = 2 / 0.9
        guessDot.isHidden = false
    }

    private func updateShadow(x: Double, altitude: Double, hidden: Bool) {
        shadow.isHidden = hidden
        let h = CGFloat(altitude)
        shadow.position = Units.point(x: x, y: 0.02)
        shadow.setScale(max(0.3, 1 - h / 45))
        shadow.alpha = 0.5 * max(0.12, 1 - h / 38)
    }

    private static func smoothstep(_ x: Double) -> CGFloat {
        let t = min(1, max(0, x))
        return CGFloat(t * t * (3 - 2 * t))
    }

    /// How far above centre the live glider rides, as a fraction of the
    /// screen height: `liveHighOffset`, unless that would put it behind the
    /// height and speed meters, as on an upright phone, where the glider
    /// sits under them instead.
    private var liveRaise: CGFloat {
        let block = hud.leftBlock
        guard size.height > 0, !block.isEmpty else { return Self.liveHighOffset }
        let gliderX = size.width * (0.5 - Self.liveLead)
        let halfGlider: CGFloat = 40   // the glider and its trail's last stretch
        guard gliderX - halfGlider < block.maxX else { return Self.liveHighOffset }
        let clear = (size.height / 2 - block.maxY - 24) / size.height
        return max(0, min(Self.liveHighOffset, clear))
    }
    static let liveLead: CGFloat = 0.15

    private func followCamera(target: CGPoint) {
        cameraNode.position = cameraTarget(for: target, scale: cameraNode.xScale)
        updateScenery()
    }

    private func cameraTarget(for target: CGPoint, scale: CGFloat) -> CGPoint {
        // Plane a little left of centre so there's room to see where it's going;
        // keep the ground in the bottom of the frame when it's low. In the
        // replay the arrows reach all round the plane, so centre it.
        let lead: CGFloat = isReplaying ? 0 : Self.liveLead
        let x = target.x + size.width * lead * scale
        let lowest = (size.height / 2 - followGroundClearance) * scale
        // Live, the glider rides above the centre when it's high, so the
        // ground below it stays in view.
        let raise = isReplaying ? 0 : size.height * liveRaise * scale
        return CGPoint(x: x, y: max(target.y - raise, lowest))
    }

    /// How far up from the bottom of the screen the ground has to stay. Live
    /// that's 18%; in the replay it's above the playback bar too, so the
    /// wreck isn't hidden behind it. The scene enters the replay a moment
    /// before the bar is on screen, so until it's measured the last measured
    /// height stands in, or an estimate on the first replay, and the camera
    /// doesn't jump when it arrives. Never more than half the screen, or the
    /// ground could rise above the centre.
    private var followGroundClearance: CGFloat {
        var fromBottom = size.height * 0.18
        if isReplaying {
            let bar: CGFloat
            if let frame = replayBarFrame {
                bar = size.height - frame.minY
            } else if let last = lastReplayBarHeight {
                bar = last
            } else {
                // Two rows under 600 points wide, one row otherwise.
                bar = safeInsets.bottom + (size.width < 600 ? 130 : 90)
            }
            fromBottom = max(fromBottom, bar + 16)
        }
        return min(fromBottom, size.height / 2)
    }

    private func updateScenery() {
        let scale = cameraNode.xScale
        let halfWidth = Units.metres(size.width * 0.5 * scale)
        let cx = Units.metres(cameraNode.position.x)
        scenery.update(visibleFrom: cx - halfWidth, to: cx + halfWidth)
    }

    // MARK: - Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let view else { return }
        if isPlanning && !planNode.isHidden {
            // A new line every time he puts his finger down, starting at the
            // glider on the cliff top wherever he touches.
            var line = PredictedPath(start: PathPoint(x: 0, y: Self.launchAltitude))
            line.extend(to: worldPoint(of: touch))
            draft = line
            drawPrediction(line, zoom: planningZoom)
            return
        }
        guard !isReplaying else { return }
        touchStartY = touch.location(in: view).y
        touchStick = 0
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if isPlanning, var line = draft, let touch = touches.first {
            line.extend(to: worldPoint(of: touch))
            draft = line
            drawPrediction(line, zoom: planningZoom)
            return
        }
        guard let touch = touches.first, let view, let start = touchStartY else { return }
        // UIKit y grows downward; dragging up is pulling back.
        touchStick = PitchControl.stick(forDrag: Double(start - touch.location(in: view).y))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishDraft()
        touchStartY = nil
        touchStick = 0
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finishDraft()
        touchStartY = nil
        touchStick = 0
    }

    /// Finger lifted: a line long enough becomes his prediction; a stray
    /// tap leaves the old one as it was.
    private func finishDraft() {
        guard var line = draft else { return }
        draft = nil
        line.finish()
        if line.isUsable { model?.prediction = line }
        drawPrediction(model?.prediction, zoom: planningZoom)
    }

    /// For CI: puts a prediction in as if he had drawn it.
    func setPrediction(_ line: PredictedPath) {
        model?.prediction = line
        drawPrediction(line, zoom: planningZoom)
    }

    // MARK: - Replay

    /// The replay zooms in until the screen's short side, inside the safe
    /// area, spans this much of the world: 2.43 m is what a 0.3 zoom shows
    /// across an iPad's 810-point side. A phone gets the same view of the
    /// arrows round the glider, not a smaller window onto them.
    static let replayViewMetres = 2.43
    /// Never closer in than the iPad's zoom.
    static let closestReplayZoom: CGFloat = 0.3

    var replayZoom: CGFloat {
        let usable = min(size.width - safeInsets.left - safeInsets.right,
                         size.height - safeInsets.top - safeInsets.bottom)
        return max(Self.closestReplayZoom, Units.points(Self.replayViewMetres) / max(usable, 1))
    }

    var recordingDuration: Double { recording.last?.time ?? 0 }
    /// The replay runs on past the impact while the pieces fly.
    var replayDuration: Double { recordingDuration + (brokeUp ? DebrisNode.duration : 0) }

    /// Stretches of the flight where the wing was past its stall break, for
    /// marking the scrubber.
    func stallIntervals() -> [ClosedRange<Double>] {
        var result: [ClosedRange<Double>] = []
        var start: Double?
        for r in recording {
            let stalled = r.wing?.isStalled ?? false
            if stalled, start == nil { start = r.time }
            if !stalled, let s = start {
                result.append(s ... r.time)
                start = nil
            }
        }
        if let s = start, let end = recording.last?.time { result.append(s ... end) }
        return result
    }

    /// When the wing was deepest into its stall, if it stalled at all.
    func deepestStallTime() -> Double? {
        let stalled = recording.filter { $0.wing?.isStalled ?? false }
        return stalled.max { abs($0.wing!.angleOfAttack) < abs($1.wing!.angleOfAttack) }?.time
    }

    func enterReplay() {
        guard !recording.isEmpty, !isReplaying else { return }
        isReplaying = true
        isRunning = false
        aircraft.clearCrash()
        trail.isHidden = true
        flightPath.isHidden = false
        replayOverlay.isHidden = false
        replayOverlay.zoom = replayZoom
        buildFlightPath()
        if let guess = model?.lastResult?.predicted, guess.count > 1 {
            let path = CGMutablePath()
            path.addLines(between: guess.map { Units.point(x: $0.x, y: $0.y) })
            predictionLine.path = path.copy(dashingWithPhase: 0, lengths: [16 * replayZoom, 9 * replayZoom])
            predictionLine.lineWidth = 5 * replayZoom
            predictionLine.isHidden = false
        }
        cameraNode.run(.scale(to: replayZoom, duration: 0.35))
    }

    func exitReplay() {
        guard isReplaying else { return }
        isReplaying = false
        trail.isHidden = false
        flightPath.isHidden = true
        replayOverlay.isHidden = true
        predictionLine.isHidden = true
        gapLine.isHidden = true
        guessDot.isHidden = true
        cameraNode.removeAllActions()
        liveZoom = targetLiveZoom(altitude: state.y)
        cameraNode.setScale(liveZoom)
    }

    private func replayFrame() -> RecordedFrame? {
        guard !recording.isEmpty, let model else { return nil }
        let index = Int((model.replayTime / Self.fixedStep).rounded()) - 1
        return recording[min(max(index, 0), recording.count - 1)]
    }

    private func advanceReplay(by dt: Double) {
        guard let model, model.isReplayPlaying else { return }
        let next = model.replayTime + dt * GameModel.replaySpeed
        if next >= replayDuration {
            model.replayTime = replayDuration
            model.isReplayPlaying = false
        } else {
            model.replayTime = next
        }
    }

    /// The whole path, faint, with the stalled stretches in red so he can see
    /// where on the flight the lift went.
    private func buildFlightPath() {
        flightPath.removeAllChildren()
        let plain = CGMutablePath()
        let stalled = CGMutablePath()
        var lastStalled: Bool?
        for (i, r) in recording.enumerated() where i % 3 == 0 || i == recording.count - 1 {
            let p = Units.point(x: r.frame.state.x, y: max(r.frame.state.y, 0))
            let isStalled = r.wing?.isStalled ?? false
            if lastStalled == nil {
                plain.move(to: p)
                stalled.move(to: p)
            } else {
                if isStalled { stalled.addLine(to: p) } else { stalled.move(to: p) }
                if isStalled || lastStalled == true { plain.move(to: p) } else { plain.addLine(to: p) }
            }
            lastStalled = isStalled
        }
        let base = SKShapeNode(path: plain)
        base.strokeColor = SKColor(white: 1, alpha: 0.55)
        base.lineWidth = 6 * replayZoom
        base.lineCap = .round
        flightPath.addChild(base)
        let red = SKShapeNode(path: stalled)
        red.strokeColor = ReplayOverlayNode.stallRed
        red.lineWidth = 10 * replayZoom
        red.lineCap = .round
        flightPath.addChild(red)
    }
}
