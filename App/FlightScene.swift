import SpriteKit
import UIKit
import FlightCore

/// The flight. Runs `Simulator` on a fixed 1/120 s step driven by the display
/// clock and draws the glider in side view with the world scrolling past.
@MainActor
final class FlightScene: SKScene {
    static let launchAltitude = Catalog.launchAltitude   // m, top of the cliff
    static let launchSpeed = Catalog.launchSpeed         // m/s, a firm level throw
    static let fixedStep = 1.0 / 120.0   // s
    static let maxFlightTime = 180.0     // s

    weak var model: GameModel?

    // Simulation
    /// Rebuilt when he changes a part or slides the ballast; fixed for the
    /// length of a flight and its replay.
    private(set) var plane = Plane.starter
    private(set) var ballast = GameModel.startingBallast
    private(set) var airframe = Catalog.airframe(for: .reference, ballast: GameModel.startingBallast)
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
    /// Sun, far hills and big slow clouds, behind everything in the world.
    private let backdrop = BackdropNode()
    private let hud = HUDNode()
    private let scenery = SceneryNode()
    private let trail = SKShapeNode()
    /// Smoke from the motor while it runs, left hanging in the air behind.
    private let smoke = SKEmitterNode()
    /// Counts up to the next stall streak.
    private var streakClock = 0.0
    /// What this flight is for: distance, the strip or the bomb run.
    private(set) var mission: Mission = .distance
    private let missionMarkers = MissionMarkers()
    /// The bomb once it is let go: when, its fall, and the point on the fall
    /// where it hits the shed or the ground.
    private var bombDrop: (time: Double, path: [PathPoint], impact: Int)?
    private let fallingBomb = BombNode()
    /// The bomb's line through the air so far, and a dotted line straight
    /// down from where he let go: the gap between them is the lesson.
    private let bombTrail = SKShapeNode()
    private let releaseLine = SKShapeNode()
    private let explosion = ExplosionNode()
    /// The bomb has hit and gone off this flight. The run ends there.
    private(set) var bombExploded = false
    /// Seconds since it went off, in the live view.
    private(set) var sinceBoom = 0.0
    /// The end card waits this long after the bang, so the explosion is seen.
    static let boomCardDelay = 1.5
    /// How the shed takes it, and which way the blast pushes it.
    private var shedReaction: DropTarget.Reaction = .none
    private var shedAway = 1.0
    /// The glider came down before its bomb did: it waits on the grass.
    private var planeDown = false
    /// The bomb-run stage for this throw: its cliff, its target, its wind.
    private(set) var stage = BombStage.number(1)
    /// This throw's wind, m/s: positive is a tailwind. Bomb runs only.
    private(set) var windX = 0.0
    /// He flew the plane into the target. It doesn't count as a hit.
    private(set) var crashedIntoTarget = false
    /// What the bang did to the plane.
    private(set) var blastEffect: Blast.Effect = .clear
    /// Stars by the rings for where the bomb went off, before the blast's
    /// penalty: what the target shows.
    private(set) var ringStars = 0
    /// Where the target was when the bomb went off, metres.
    private(set) var boomTargetX: Double?
    /// The plane is gone: caught in the blast, or flown into the target.
    private var planeLost = false
    /// The truck stops where it is once a bomb has rocked it.
    private var targetStopTime: Double?
    private let sootPuff = SootPuffNode()
    /// Points at the target from the screen's edge while it's out of view.
    private let targetPointer = TargetPointerNode()
    /// How far the live camera has eased into the aiming view (0 to 1), and
    /// how it frames the plane and the target: a zoom, and where the plane
    /// sits in view points.
    private var aimBlend: CGFloat = 0
    private var aimFrame = AimLayout(zoom: 1, planeLeft: 40, topLimit: 30)
    /// The aiming view starts when the target is this close ahead, metres.
    static let aimRange = 90.0
    /// How far back the aiming view may pull: far enough to see the stage 3
    /// tailwind lead (about 45 m) on an upright phone. Further out than the
    /// flying limits above, so the plane is drawn larger out there.
    static let aimMaxZoom: CGFloat = 15
    private var cliffNode: SKNode?
    private var drawnCliffTop = 0.0
    /// Top of the cliff for this throw: a bomb-run stage may stand on a
    /// higher one.
    var cliffTop: Double { mission == .drop ? stage.cliffHeight : Self.launchAltitude }
    /// How far the live camera leads the glider, eased so it doesn't jump
    /// when the camera moves to the bomb and the explosion, which it centres.
    private var cameraLead: CGFloat = 1
    /// Whether the last touchdown was gentle enough to count as a landing.
    private(set) var touchdownGentle = false
    /// Day most times; now and then a sunset, for something new to see.
    private(set) var timeOfDay: TimeOfDay = Int.random(in: 0..<3) == 0 ? .sunset : .day
    /// The glider's shadow on the ground, straight below it. Dark and wide
    /// near the ground, small and faint high up, so he can read his height
    /// off the grass without looking at a meter.
    private let shadow = SKShapeNode(ellipseOf: CGSize(width: Units.points(1.1), height: Units.points(0.16)))
    private var trailPoints: [CGPoint] = []
    private lazy var aircraft = AircraftNode(airframe: airframe, plane: plane, ballast: ballast)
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
    /// On a bomb run the camera may pull back further, so the target is in
    /// view from the high cliff: the plane is smaller, but he's aiming.
    static let bombRunMaxZoom: CGFloat = 7.0
    var maxZoom: CGFloat { cliffTop > Self.launchAltitude ? Self.bombRunMaxZoom : Self.maxLiveZoom }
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

    // Planning: the whole course in view, true scale, with the star flags
    // standing on it and his last flight drawn faintly.
    /// What the planning view shows, in metres: from just behind the cliff to
    /// past the last star flag (1400 ft), up to above the cliff top.
    static let planMinX = -12.0
    static let planMaxX = 470.0
    static let planMaxY = 42.0
    /// Screen points under the ground line kept for the hangar panel and
    /// the Throw button; ContentView reports their height.
    var planBottomReserve: CGFloat {
        guard let panel = planningPanelFrame else { return 150 }
        return max(60, size.height - safeInsets.bottom - panel.minY + 10)
    }
    /// The hangar panel and Throw button, in view coordinates.
    var planningPanelFrame: CGRect?
    /// The bomb run's stage buttons under the chips at the top, in view
    /// coordinates, when they're up: the course fits below them.
    var stageBarFrame: CGRect?
    /// Screen points kept clear above the course for the chips (and the
    /// stage buttons).
    private var planTopReserve: CGFloat {
        guard let bar = stageBarFrame else { return 60 }
        return max(60, bar.maxY - safeInsets.top + 12)
    }
    static let launchColour = SKColor(red: 1.0, green: 0.55, blue: 0.10, alpha: 1)
    private let planNode = SKNode()
    private let startMarker = SKShapeNode(circleOfRadius: 10)
    /// A red pole every 100 ft, with its distance on it where there's room.
    private var rulerPoles: [RulerPole] = []
    private var rulerZoom: CGFloat = 0
    private let ghostLine = SKShapeNode()
    /// The star flags, on the ground: on the planning screen, in flight and
    /// in the replay, so he can see the next one coming.
    private var starFlags: [StarFlagNode] = []
    private var drawnPlanZoom: CGFloat = 0

    // Ghosts: other players' best flights (or his own, alone), flown
    // alongside his in step with his clock. Hidden in the replay, which is
    // for looking at his own flight.
    private let ghostLayer = SKNode()
    private var ghostNodes: [GhostNode] = []
    /// Seconds since the throw, for the ghosts. Runs on after he has come
    /// down, so a ghost that's still in the air finishes its flight.
    private(set) var ghostClock = 0.0

    var isPlanning: Bool { model?.phase == .ready }
    private var zoomAtImpact: CGFloat = 1
    private var frameDT = 0.0

    // Stall speed of the wing, for the speed meter's warning band.
    private var stallSpeed: Double { airframe.stallSpeed }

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
        backdrop.zPosition = -90
        backdrop.apply(timeOfDay)
        screenNode.addChild(backdrop)
        hud.zPosition = 100
        targetPointer.zPosition = 90
        targetPointer.isHidden = true
        screenNode.addChild(targetPointer)
        screenNode.addChild(hud)

        scenery.zPosition = -10
        addChild(scenery)
        rebuildCliff()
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
        setUpSmoke()
        debris.zPosition = 10
        addChild(debris)
        ghostLayer.zPosition = 7
        addChild(ghostLayer)

        ghostLine.strokeColor = SKColor(white: 1, alpha: 0.6)
        ghostLine.lineCap = .round
        ghostLine.zPosition = 6
        planNode.addChild(ghostLine)
        startMarker.fillColor = Self.launchColour.withAlphaComponent(0.35)
        startMarker.strokeColor = Self.launchColour
        startMarker.position = Units.point(x: 0, y: cliffTop)
        startMarker.zPosition = 9
        planNode.addChild(startMarker)
        var feet = 100
        while Feet.toMetres(Double(feet)) <= Self.planMaxX {
            let pole = RulerPole(feet: feet)
            pole.position = Units.point(x: Feet.toMetres(Double(feet)), y: 0)
            pole.zPosition = 4
            planNode.addChild(pole)
            rulerPoles.append(pole)
            feet += 100
        }
        planNode.isHidden = true
        addChild(planNode)

        for (i, metres) in StarFlags.metres.enumerated() {
            let flag = StarFlagNode(feet: Int(StarFlags.feet[i]))
            flag.position = Units.point(x: metres, y: 0)
            flag.zPosition = 18
            addChild(flag)
            starFlags.append(flag)
        }

        missionMarkers.zPosition = 2
        missionMarkers.configure(mission, stage: stage)
        missionMarkers.setWind(windX)
        addChild(missionMarkers)
        sootPuff.zPosition = 11
        addChild(sootPuff)
        fallingBomb.zPosition = 9
        fallingBomb.isHidden = true
        addChild(fallingBomb)
        bombTrail.zPosition = 5
        bombTrail.strokeColor = SKColor(red: 1.0, green: 0.55, blue: 0.10, alpha: 0.9)
        bombTrail.lineCap = .round
        addChild(bombTrail)
        releaseLine.zPosition = 5
        releaseLine.strokeColor = SKColor(white: 1, alpha: 0.85)
        releaseLine.isHidden = true
        addChild(releaseLine)
        explosion.zPosition = 12
        addChild(explosion)

        flightPath.zPosition = 6
        flightPath.isHidden = true
        addChild(flightPath)
        replayOverlay.zPosition = 20
        replayOverlay.isHidden = true
        addChild(replayOverlay)

        hud.configure(maxAltitude: cliffTop + 8, maxSpeed: 22, stallSpeed: stallSpeed)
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
        sky.texture = SKTexture(image: Self.skyImage(size: size, time: timeOfDay))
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

    /// Sets the mission for the next throw: its markers on the course, and
    /// the star flags only for distance.
    func setMission(_ mission: Mission) {
        guard !isRunning, !isReplaying else { return }
        self.mission = mission
        missionMarkers.configure(mission, stage: stage)
        // A rebuilt course has new windsocks: point them for this throw.
        missionMarkers.setWind(windX)
        for flag in starFlags { flag.isHidden = mission != .distance }
        aircraft.showBomb(mission == .drop)
        refreshCourse()
    }

    /// Sets the bomb-run stage and the wind for the next throw.
    func setStage(_ stage: BombStage, wind: Double) {
        guard !isRunning, !isReplaying else { return }
        self.stage = stage
        windX = stage.hasWind ? wind : 0
        missionMarkers.configure(mission, stage: stage)
        missionMarkers.setWind(windX)
        refreshCourse()
    }

    /// After a change of mission or stage: the cliff, where the throw
    /// starts, and the plane back on the cliff top.
    private func refreshCourse() {
        guard isSetUp else { return }
        rebuildCliff()
        startMarker.position = Units.point(x: 0, y: cliffTop)
        hud.configure(maxAltitude: cliffTop + 8, maxSpeed: 22, stallSpeed: stallSpeed)
        drawnPlanZoom = 0
        resetToLaunch()
    }

    private func rebuildCliff() {
        guard cliffNode == nil || drawnCliffTop != cliffTop else { return }
        cliffNode?.removeFromParent()
        let cliff = SceneryNode.makeCliff(top: cliffTop)
        addChild(cliff)
        cliffNode = cliff
        drawnCliffTop = cliffTop
    }

    /// The flight is over the target: the plane itself is inside the shed
    /// or the truck. Checked at the nose, the middle and the tail.
    private func planeHitsTarget() -> Bool {
        guard mission == .drop else { return false }
        let c = cos(state.pitch), sn = sin(state.pitch)
        let cg = simulator.airframe.centreOfGravityX
        return [0.45, 0.0, -0.75].contains { bx in
            let rx = bx - cg
            return stage.contains(x: state.x + rx * c, y: state.y + rx * sn, time: simTime)
        }
    }

    /// He flew into the target. The bomb still under the wing goes off
    /// right there, and takes the plane with it; the target only rocks.
    private func flewIntoTarget() {
        crashedIntoTarget = true
        planeLost = true
        model?.bombRunOver()
        bombExploded = true
        sinceBoom = 0
        blastEffect = .wrecked
        if let drop = bombDrop {
            // A bomb still in the air stops where it is.
            let i = max(0, min(drop.impact, Int(((simTime - drop.time) / Bomb.step).rounded())))
            bombDrop = (drop.time, drop.path, i)
        }
        explosion.build(atX: state.x, y: max(state.y, 0))
        ringStars = 0
        shedReaction = .rocked
        boomTargetX = stage.targetX(at: simTime)
        shedAway = state.x <= (boomTargetX ?? 0) ? 1 : -1
        targetStopTime = simTime
    }

    /// Where the target is `time` seconds into the flight: the truck drives
    /// until a bomb rocks it.
    private func targetX(at time: Double) -> Double {
        stage.targetX(at: min(time, targetStopTime ?? .infinity))
    }

    /// Lets the bomb go, with the glider's own speed at that point (its
    /// pitching included). The glider flies on lighter. Returns false if
    /// there's nothing to drop.
    @discardableResult
    func dropBomb() -> Bool {
        guard isRunning, mission == .drop, bombDrop == nil, !planeDown, !bombExploded else { return false }
        let loaded = simulator.airframe
        let rx = Bomb.x - loaded.centreOfGravityX, ry = Bomb.y - loaded.centreOfGravityY
        let c = cos(state.pitch), s = sin(state.pitch)
        let wx = rx * c - ry * s, wy = rx * s + ry * c
        let path = Bomb.fall(fromX: state.x + wx, y: state.y + wy,
                             velocityX: state.velocityX - state.pitchRate * wy,
                             velocityY: state.velocityY + state.pitchRate * wx,
                             windX: simulator.windX)
        bombDrop = (simTime, path, stage.impactIndex(path, releaseTime: simTime))
        var light = airframe
        light.thrust = simulator.airframe.thrust
        simulator.airframe = light
        drawReleaseLine()
        return true
    }

    var bombDropped: Bool { bombDrop != nil }
    /// Where the bomb went off, metres: along the ground, and how high.
    var bombImpact: PathPoint? { bombDrop.map { $0.path[$0.impact] } }
    /// Where he let it go, metres along the ground.
    var bombReleaseX: Double? { bombDrop?.path.first?.x }
    /// How high he let it go, metres.
    var bombReleaseHeight: Double? { bombDrop?.path.first?.y }
    /// When he let it go, seconds into the flight.
    var bombReleaseTime: Double? { bombDrop?.time }
    /// Where the bomb would have gone off in still air, let go at the same
    /// place with the same speed through the air: how much the wind moved it.
    var stillAirImpactX: Double? {
        guard let drop = bombDrop, drop.path.count > 1, simulator.windX != 0 else { return nil }
        let a = drop.path[0], b = drop.path[1]
        let vx = (b.x - a.x) / Bomb.step - simulator.windX
        let vy = (b.y - a.y) / Bomb.step
        return Bomb.fall(fromX: a.x, y: a.y, velocityX: vx, velocityY: vy).last?.x
    }
    /// When it goes off, seconds into the flight.
    var bombImpactTime: Double? { bombDrop.map { $0.time + Double($0.impact) * Bomb.step } }

    /// The dotted line from where he let go straight down to the grass.
    private func drawReleaseLine() {
        guard let start = bombDrop?.path.first else { releaseLine.path = nil; return }
        let path = CGMutablePath()
        path.move(to: Units.point(x: start.x, y: start.y))
        path.addLine(to: Units.point(x: start.x, y: 0))
        let scale = max(cameraNode.xScale, 0.3)
        releaseLine.path = path.copy(dashingWithPhase: 0, lengths: [6 * scale, 6 * scale])
        releaseLine.lineWidth = 2.5 * scale
        drawnReleaseScale = scale
    }
    private var drawnReleaseScale: CGFloat = 0

    /// The bomb hung on the glider before the drop and falling after it, at
    /// `time` seconds into the flight (live or replay). Returns where it is
    /// while it falls, for the camera.
    private func showBomb(at time: Double) -> CGPoint? {
        guard mission == .drop else {
            fallingBomb.isHidden = true
            bombTrail.path = nil
            releaseLine.isHidden = true
            return nil
        }
        guard let drop = bombDrop, time >= drop.time else {
            aircraft.showBomb(true)
            fallingBomb.isHidden = true
            bombTrail.path = nil
            releaseLine.isHidden = true
            return nil
        }
        aircraft.showBomb(false)
        let i = min(drop.impact, Int(((time - drop.time) / Bomb.step).rounded()))
        let scale = cameraNode.xScale
        releaseLine.isHidden = false
        if abs(scale - drawnReleaseScale) / max(drawnReleaseScale, 0.01) > 0.1 { drawReleaseLine() }
        // Its line so far, a few points a frame.
        let line = CGMutablePath()
        line.addLines(between: stride(from: 0, through: i, by: 3).map {
            Units.point(x: drop.path[$0].x, y: drop.path[$0].y)
        } + [Units.point(x: drop.path[i].x, y: drop.path[i].y)])
        bombTrail.path = line
        bombTrail.lineWidth = 3 * scale
        let gone = bombExploded && i >= drop.impact
        fallingBomb.isHidden = gone
        guard !gone else { return nil }
        let p = drop.path[i]
        let point = Units.point(x: p.x, y: p.y)
        fallingBomb.position = point
        // Its fins keep it pointing along its path.
        let j = min(i + 1, drop.path.count - 1), k = max(j - 2, 0)
        let dx = drop.path[j].x - drop.path[k].x, dy = drop.path[j].y - drop.path[k].y
        if dx * dx + dy * dy > 1e-10 { fallingBomb.zRotation = CGFloat(atan2(dy, dx)) }
        // Drawn a little larger when the camera is far out, so he can see it.
        fallingBomb.setScale(max(1, scale * 0.6))
        return point
    }

    /// The bomb has reached the shed or the grass: it goes off and the run
    /// is over. The glider flies on out of the picture while the smoke
    /// clears, but the flight's recording stops here.
    private func explode() {
        guard let impact = bombImpact, let t = bombImpactTime, !bombExploded else { return }
        bombExploded = true
        sinceBoom = 0
        explosion.build(atX: impact.x, y: impact.y)
        let targetAt = targetX(at: t)
        boomTargetX = targetAt
        ringStars = stage.stars(impactX: impact.x, time: t)
        shedReaction = DropTarget.reaction(stars: ringStars)
        shedAway = impact.x <= targetAt ? 1 : -1
        if shedReaction != .none { targetStopTime = t }
        // How close the plane is to the bang decides what it does to it.
        let dx = state.x - impact.x, dy = max(state.y, 0) - impact.y
        blastEffect = Blast.effect(distance: (dx * dx + dy * dy).squareRoot())
        planeLost = blastEffect == .wrecked
    }

    /// The shed, `time` seconds after the bang (negative: before it).
    private func showShed(boomTime: Double?, clock: Double) {
        let started = boomTime.map { $0 >= 0 && bombExploded } ?? false
        if let truck = missionMarkers.truck {
            let x = targetX(at: clock)
            missionMarkers.placeTarget(x: x)
            truck.show(started ? shedReaction : .none, awayFromBlast: shedAway, at: boomTime ?? 0,
                       distance: x - stage.targetStartX)
        }
        guard let shed = missionMarkers.shed else { return }
        guard let t = boomTime, started else {
            shed.show(.none, awayFromBlast: 1, at: 0)
            return
        }
        shed.show(shedReaction, awayFromBlast: shedAway, at: t)
    }

    /// Switches between day and sunset: sky, sun, hills and haze.
    func setTimeOfDay(_ time: TimeOfDay) {
        timeOfDay = time
        backdrop.apply(time)
        if isSetUp { layoutScreen() }
    }

    private static func skyImage(size: CGSize, time: TimeOfDay) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: max(size.height, 4)), format: format)
        return renderer.image { ctx in
            // Day: deep blue overhead, fading to a pale, slightly warm haze
            // at the horizon. Sunset: dusky violet overhead through rose to
            // orange and gold at the horizon.
            let stops: [UIColor]
            switch time {
            case .day:
                stops = [UIColor(red: 0.18, green: 0.45, blue: 0.86, alpha: 1),
                         UIColor(red: 0.42, green: 0.68, blue: 0.95, alpha: 1),
                         UIColor(red: 0.80, green: 0.90, blue: 0.98, alpha: 1),
                         UIColor(red: 0.97, green: 0.94, blue: 0.86, alpha: 1)]
            case .sunset:
                stops = [UIColor(red: 0.20, green: 0.20, blue: 0.46, alpha: 1),
                         UIColor(red: 0.58, green: 0.38, blue: 0.62, alpha: 1),
                         UIColor(red: 0.98, green: 0.58, blue: 0.40, alpha: 1),
                         UIColor(red: 1.00, green: 0.80, blue: 0.50, alpha: 1)]
            }
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: stops.map(\.cgColor) as CFArray,
                                      locations: [0, 0.45, 0.85, 1])!
            ctx.cgContext.drawLinearGradient(
                gradient, start: .zero, end: CGPoint(x: 0, y: max(size.height, 4)), options: [])
        }
    }

    // MARK: - Effects

    /// A soft white dot, for smoke.
    private static let puffTexture: SKTexture = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: 32, height: 32)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: 16, y: 16), startRadius: 0,
                                             endCenter: CGPoint(x: 16, y: 16), endRadius: 16, options: [])
        }
        return SKTexture(image: image)
    }()

    private func setUpSmoke() {
        smoke.particleTexture = Self.puffTexture
        smoke.particleBirthRate = 0
        smoke.particleLifetime = 1.8
        smoke.particleLifetimeRange = 0.5
        smoke.particleAlpha = 0.5
        smoke.particleAlphaSpeed = -0.26
        smoke.particleScale = 0.30
        smoke.particleScaleRange = 0.10
        smoke.particleScaleSpeed = 0.45
        smoke.particleSpeed = 6
        smoke.particleSpeedRange = 5
        smoke.emissionAngleRange = 2 * .pi
        smoke.particleColor = SKColor(white: 0.94, alpha: 1)
        smoke.particleColorBlendFactor = 1
        smoke.zPosition = 9
        smoke.targetNode = self
        addChild(smoke)
    }

    /// Smoke while the motor runs, live only: puffs left in the air mark
    /// where the power was on.
    private func updateSmoke() {
        let running = isRunning && aircraft.hasPropeller && simTime < Catalog.motorSeconds
        smoke.particleBirthRate = running ? 45 : 0
        if running { smoke.position = aircraft.convert(aircraft.exhaustPoint, to: self) }
    }

    /// Short white streaks tumbling off the top of the wing once it is past
    /// its stall break: the air no longer follows the wing. More streaks the
    /// deeper the stall. Live, and in the replay while it plays.
    private func updateStallStreaks(diagnostics: [PanelDiagnostic]?, state: FlightState) {
        let playing = isRunning || (isReplaying && (model?.isReplayPlaying ?? false))
        guard playing, !aircraft.isHidden,
              let severity = diagnostics?.first(where: { $0.panelID == "wing" })?.stallSeverity,
              severity > 0.25 else {
            streakClock = 0
            return
        }
        let replaySlow = isReplaying ? 0.25 : 1   // the replay runs at quarter speed
        streakClock += frameDT * (10 + 30 * severity) * replaySlow
        var spawned = 0
        while streakClock >= 1 && spawned < 4 {
            streakClock -= 1
            spawned += 1
            spawnStreak(state: state, slow: replaySlow)
        }
    }

    private func spawnStreak(state: FlightState, slow: Double) {
        let pitch = state.pitch
        // Over the back half of the wing's top, where the flow breaks away.
        let bx = Double.random(in: -0.20 ... 0.02), by = Double.random(in: 0.03 ... 0.12)
        let p = CGPoint(x: aircraft.position.x + Units.points(bx * cos(pitch) - by * sin(pitch)),
                        y: aircraft.position.y + Units.points(bx * sin(pitch) + by * cos(pitch)))
        // The way the air streams past the glider: opposite its velocity.
        let flow = atan2(-state.velocityY, -state.velocityX)
        let streak = SKSpriteNode(color: SKColor(white: 1, alpha: 1),
                                  size: CGSize(width: Units.points(Double.random(in: 0.10 ... 0.20)),
                                               height: max(Units.points(0.008), 0.8 * cameraNode.xScale)))
        streak.name = "stallStreak"
        streak.alpha = 0.8
        streak.position = p
        streak.zRotation = CGFloat(flow + Double.random(in: -0.5 ... 0.5))
        streak.zPosition = 11
        addChild(streak)
        let swirl = flow + Double.random(in: -0.9 ... 0.9)
        let drift = CGVector(dx: Units.points(0.25 * cos(swirl)), dy: Units.points(0.25 * sin(swirl) + 0.08))
        let life = 0.45 / slow
        streak.run(.sequence([
            .group([.move(by: drift, duration: life),
                    .rotate(byAngle: CGFloat.random(in: -1.2 ... 1.2), duration: life),
                    .fadeOut(withDuration: life)]),
            .removeFromParent()
        ]))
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

    /// The planning screen: whole course in view, his last flight and the
    /// star flags drawn on it, ready for the hangar or a throw.
    func enterPlanning() {
        exitReplay()
        isRunning = false
        pendingStart = false
        cameraNode.removeAllActions()
        resetToLaunch()
        trail.path = nil
        drawnPlanZoom = 0
        rulerZoom = 0
        planNode.isHidden = false
        hud.isHidden = true
        scenery.showsPostLabels = false
    }

    /// Sets the plane and the ballast, on the planning screen only: rebuilds
    /// the airframe, the simulator and the drawings that are built from it.
    func setPlane(_ plane: Plane, ballast: Double) {
        guard !isRunning, !isReplaying, plane != self.plane || ballast != self.ballast else { return }
        self.plane = plane
        self.ballast = ballast
        airframe = Catalog.airframe(for: plane.build, ballast: ballast)
        simulator = Simulator(airframe: airframe)
        guard isSetUp else { return }
        let oldAircraft = aircraft
        aircraft = AircraftNode(airframe: airframe, plane: plane, ballast: ballast)
        aircraft.zPosition = oldAircraft.zPosition
        aircraft.position = oldAircraft.position
        aircraft.zRotation = oldAircraft.zRotation
        oldAircraft.parent?.addChild(aircraft)
        oldAircraft.removeFromParent()
        aircraft.showBomb(mission == .drop)
        let oldOverlay = replayOverlay
        replayOverlay = ReplayOverlayNode(airframe: airframe)
        replayOverlay.zPosition = oldOverlay.zPosition
        replayOverlay.isHidden = true
        oldOverlay.parent?.addChild(replayOverlay)
        oldOverlay.removeFromParent()
        hud.configure(maxAltitude: cliffTop + 8, maxSpeed: 22, stallSpeed: stallSpeed)
    }

    private func leavePlanning() {
        planNode.isHidden = true
        hud.isHidden = false
        scenery.showsPostLabels = true
    }

    /// Fits the course into the safe area above the Throw button.
    var planningZoom: CGFloat {
        let width = max(size.width - safeInsets.left - safeInsets.right - 24, 1)
        let height = max(size.height - safeInsets.top - safeInsets.bottom - planBottomReserve - planTopReserve, 1)
        return max(Units.points(Self.planMaxX - Self.planMinX) / width,
                   Units.points(max(Self.planMaxY, cliffTop + 12)) / height)
    }

    private func placePlanningCamera() {
        let zoom = planningZoom
        cameraNode.setScale(zoom)
        // Ground line just above the reserve for the Throw button.
        let groundFromBottom = safeInsets.bottom + planBottomReserve
        let midX = (Self.planMinX + Self.planMaxX) / 2
        let x = Units.points(midX) - (safeInsets.left - safeInsets.right) / 2 * zoom
        cameraNode.position = CGPoint(x: x, y: (size.height / 2 - groundFromBottom) * zoom)
        if zoom != drawnPlanZoom { redrawPlanning(zoom: zoom) }
        let halfWidth = Units.metres(size.width * 0.5 * zoom)
        let cx = Units.metres(cameraNode.position.x)
        scenery.update(visibleFrom: cx - halfWidth, to: cx + halfWidth)
        backdrop.update(cameraX: cameraNode.position.x, groundY: groundFromBottom - size.height / 2,
                        zoom: zoom, size: size)

        showStarFlags(reachedBy: nil)
        // A pole's tag right by a flag would sit under the flag's own.
        let flagXs = starFlags.map(\.position.x)
        let pinTags = layoutPinTags(zoom: zoom, flagXs: flagXs)
        for pole in rulerPoles {
            let nearFlag = flagXs.contains { abs(pole.position.x - $0) / zoom < 48 }
            let nearPin = pinTags.contains { abs(pole.position.x - $0) / zoom < 52 }
            pole.crowded = nearFlag || nearPin
        }
    }

    /// The flags stay the same size on screen; the ones he has flown past
    /// light up.
    private func showStarFlags(reachedBy distance: Double?) {
        let scale = cameraNode.xScale
        missionMarkers.update(scale: scale)
        for (i, flag) in starFlags.enumerated() {
            flag.isHidden = mission != .distance
            flag.setScale(scale)
            flag.reached = distance.map { $0 >= StarFlags.metres[i] } ?? false
        }
    }

    /// Line widths and markers are sized in screen points, so they are
    /// redrawn whenever the planning zoom changes.
    private func redrawPlanning(zoom: CGFloat) {
        drawnPlanZoom = zoom
        startMarker.setScale(1.1 * zoom)
        startMarker.lineWidth = 2.5 / 1.1
        layoutRuler(zoom: zoom)

        if let ghost = model?.lastFlownPath, ghost.count > 1 {
            let path = CGMutablePath()
            path.addLines(between: ghost.map { Units.point(x: $0.x, y: $0.y) })
            ghostLine.path = path.copy(dashingWithPhase: 0, lengths: [2 * zoom, 7 * zoom])
            ghostLine.lineWidth = 3 * zoom
        } else {
            ghostLine.path = nil
        }
    }

    /// Poles stay the same size on screen. Every one gets its distance when
    /// they're far enough apart; otherwise every other one, or every fifth.
    private func layoutRuler(zoom: CGFloat) {
        guard zoom != rulerZoom else { return }
        rulerZoom = zoom
        let pointsPer100 = Units.points(Feet.toMetres(100)) / zoom
        let step = [100, 200, 500, 1000].first { CGFloat($0) / 100 * pointsPer100 >= 72 } ?? 1000
        for pole in rulerPoles {
            pole.setScale(zoom)
            pole.showsLabel = pole.feet % step == 0
        }
    }

    /// The flight so far, in metres, for scoring and for next time's ghost.
    func flownPath() -> [PathPoint] {
        var path = [PathPoint(x: 0, y: cliffTop)]
        for (i, r) in recording.enumerated() where i % 6 == 0 || i == recording.count - 1 {
            path.append(PathPoint(x: r.frame.state.x, y: max(r.frame.state.y, 0)))
        }
        return path
    }

    private func resetToLaunch() {
        state = FlightState.launched(from: 0, cliffTop, speed: Self.launchSpeed, angle: 0)
        // Thrown at the usual speed through the air, whatever the wind.
        let wind = mission == .drop ? windX : 0
        state.velocityX += wind
        simulator.windX = wind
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
        children.filter { $0.name == "stallStreak" }.forEach { $0.removeFromParent() }
        smoke.resetSimulation()
        // A bomb run starts with the bomb on: real weight.
        bombDrop = nil
        bombExploded = false
        sinceBoom = 0
        planeDown = false
        shedReaction = .none
        crashedIntoTarget = false
        blastEffect = .clear
        ringStars = 0
        boomTargetX = nil
        planeLost = false
        targetStopTime = nil
        sootPuff.isHidden = true
        targetPointer.isHidden = true
        aimBlend = 0
        explosion.clear()
        bombTrail.path = nil
        releaseLine.path = nil
        releaseLine.isHidden = true
        cameraLead = 1
        touchdownGentle = false
        fallingBomb.isHidden = true
        simulator.airframe = mission == .drop ? Bomb.carried(by: airframe) : airframe
        aircraft.showBomb(mission == .drop)
        missionMarkers.shed?.show(.none, awayFromBlast: 1, at: 0)
        missionMarkers.truck?.show(.none, awayFromBlast: 1, at: 0, distance: 0)
        missionMarkers.placeTarget(x: stage.targetStartX)
        aircraft.clearCrash()
        debris.clear()
        brokeUp = false
        sinceImpact = 0
        ghostClock = 0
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
        return min(maxZoom, max(1, needed))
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
        if bombExploded && !isReplaying {
            sinceBoom += dt
            // The run ended with the bang; the card follows once it's seen.
            if isRunning && sinceBoom >= Self.boomCardDelay { endFlight(.exploded) }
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
        if isRunning {
            ghostClock = simTime
        } else if !isReplaying && !isPlanning && lastFrame != nil {
            ghostClock += dt
        }
        render()
    }

    // MARK: - Ghosts

    struct Ghost {
        let run: GhostRun
        let colour: SKColor
        let label: String
    }

    /// The ghosts to race on the next throw. Set on the planning screen.
    func setGhosts(_ ghosts: [Ghost]) {
        ghostLayer.removeAllChildren()
        ghostNodes = ghosts.map { ghost in
            let node = GhostNode(run: ghost.run, colour: ghost.colour, label: ghost.label)
            ghostLayer.addChild(node)
            return node
        }
    }

    /// This flight, kept so it can be raced as a ghost.
    func ghostRun() -> GhostRun {
        var samples = [GhostSample(t: 0, x: 0, y: Self.launchAltitude, pitch: 0)]
        for (i, r) in recording.enumerated() where i % 6 == 5 || i == recording.count - 1 {
            let s = r.frame.state
            samples.append(GhostSample(t: r.time, x: s.x, y: max(s.y, 0), pitch: s.pitch))
        }
        return GhostRun(samples: samples, distance: max(0, state.x))
    }

    private func showGhosts(planning: Bool) {
        ghostLayer.isHidden = isReplaying
        guard !isReplaying else { return }
        let scale = cameraNode.xScale
        if planning {
            for node in ghostNodes { node.show(time: nil, scale: scale) }
            return
        }
        // What's on screen, inside the safe area and a little in from it.
        let c = cameraNode.position
        let margin: CGFloat = 28
        let visible = CGRect(
            x: c.x + (-size.width / 2 + safeInsets.left + margin) * scale,
            y: c.y + (-size.height / 2 + safeInsets.bottom + margin) * scale,
            width: max(size.width - safeInsets.left - safeInsets.right - 2 * margin, 1) * scale,
            height: max(size.height - safeInsets.top - safeInsets.bottom - 2 * margin, 1) * scale)
        // The meters and the feet box, in world points, for the pointers to
        // keep off.
        let blocks: [CGRect?] = view == nil ? []
            : [hud.leftBlock, hud.rightBlock, hud.showsReadout ? hud.readoutBlock : nil]
        let avoid = blocks.compactMap { rect -> CGRect? in
            guard let rect, !rect.isEmpty else { return nil }
            let a = convertPoint(fromView: CGPoint(x: rect.minX, y: rect.minY))
            let b = convertPoint(fromView: CGPoint(x: rect.maxX, y: rect.maxY))
            return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
        }
        for node in ghostNodes { node.show(time: ghostClock, scale: scale, visible: visible, avoid: avoid) }
    }

    /// Planning view: the ghosts' distance tags go up a level where they
    /// would overlap each other or his flag's tag, and a ruler pole's tag
    /// gives way to a ghost's beside it. Screen points throughout.
    private func layoutPinTags(zoom: CGFloat, flagXs: [CGFloat]) -> [CGFloat] {
        // Taken stretches across the screen at each level.
        var taken: [[ClosedRange<CGFloat>]] = []
        func occupy(_ level: Int, _ span: ClosedRange<CGFloat>) {
            while taken.count <= level { taken.append([]) }
            taken[level].append(span)
        }
        func free(_ level: Int, _ span: ClosedRange<CGFloat>) -> Bool {
            level >= taken.count || !taken[level].contains { $0.overlaps(span) }
        }
        for flagX in flagXs {
            // A flag's tag sits about as high as levels 0 and 1.
            let x = flagX / zoom
            occupy(0, (x - 45) ... (x + 45))
            occupy(1, (x - 45) ... (x + 45))
        }
        var levelZero: [CGFloat] = []
        for node in ghostNodes.sorted(by: { $0.pinX < $1.pinX }) {
            let x = node.pinX / zoom
            let half = node.pinTagWidth / 2 + 4
            let span = (x - half) ... (x + half)
            var level = 0
            while !free(level, span) { level += 1 }
            occupy(level, span)
            node.setPinTagLevel(level)
            if level == 0 { levelZero.append(node.pinX) }
        }
        return levelZero
    }

    /// Seconds left to hold the flight still for a CI screenshot.
    var demoHold = 0.0

    private func advance(by dt: Double) {
        accumulator += dt
        while accumulator >= Self.fixedStep && isRunning {
            accumulator -= Self.fixedStep

            if bombExploded {
                // After the bang: the glider flies on out of the picture,
                // unrecorded, until the end card comes up. Unless the bang
                // took it.
                if state.y > 0 && !planeLost {
                    let frame = simulator.step(state, dt: Self.fixedStep, elevator: elevator)
                    state = frame.state
                    lastFrame = frame
                    stepCount += 1
                    if stepCount % 4 == 0 { appendTrail() }
                }
                continue
            }

            if planeDown, let last = lastFrame {
                // Down on the grass before its bomb: the glider waits, and
                // the clock runs on for the bomb.
                simTime += Self.fixedStep
                recording.append(RecordedFrame(time: simTime, frame: last, stick: 0, elevator: elevator))
            } else {
                stick = autopilot?.stick(at: simTime) ?? touchStick
                let target = PitchControl.elevator(forStick: stick)
                elevator += (target - elevator) * min(1, Self.fixedStep / PitchControl.servoTimeConstant)

                // The propeller runs for a short burst after the throw.
                if airframe.thrust > 0 {
                    simulator.airframe.thrust = simTime < Catalog.motorSeconds ? airframe.thrust : 0
                }
                let frame = simulator.step(state, dt: Self.fixedStep, elevator: elevator)
                simTime += Self.fixedStep
                stepCount += 1
                state = frame.state
                lastFrame = frame
                recording.append(RecordedFrame(time: simTime, frame: frame, stick: stick, elevator: elevator))

                if stepCount % 4 == 0 { appendTrail() }
            }

            let bombFalling = bombDrop != nil && !bombExploded
            if let t = bombImpactTime, simTime >= t - 1e-9 {
                explode()
            } else if planeDown {
                continue
            } else if planeHitsTarget() {
                flewIntoTarget()
            } else if state.y <= 0 {
                if bombFalling { touchDownBeforeBomb() } else { touchDown() }
            } else if simTime >= Self.maxFlightTime && !bombFalling {
                endFlight(.landed)
            }
        }
    }

    /// The glider reached the grass while its bomb was still falling: dust
    /// or a thump, but the run goes on until the bomb lands.
    private func touchDownBeforeBomb() {
        let sink = -state.velocityY
        var pitch = state.pitch.truncatingRemainder(dividingBy: 2 * .pi)
        if pitch > .pi { pitch -= 2 * .pi }
        if pitch < -.pi { pitch += 2 * .pi }
        touchdownGentle = Touchdown.isGentle(sinkRate: sink, pitch: pitch, speed: state.speed)
        if touchdownGentle { aircraft.runLandingDust() } else { aircraft.runCrashPuff(breakup: false) }
        planeDown = true
    }

    private func touchDown() {
        let sink = -state.velocityY
        var pitch = state.pitch.truncatingRemainder(dividingBy: 2 * .pi)
        if pitch > .pi { pitch -= 2 * .pi }
        if pitch < -.pi { pitch += 2 * .pi }
        let gentle = Touchdown.isGentle(sinkRate: sink, pitch: pitch, speed: state.speed)
        touchdownGentle = gentle
        if gentle {
            aircraft.runLandingDust()
        } else {
            let breaks = sink >= DebrisNode.breakupSinkRate
            aircraft.runCrashPuff(breakup: breaks)
            if breaks { breakUp() }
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
            if aircraft.xScale != 1 { aircraft.setScale(1) }
            aircraft.position = Units.point(x: state.x, y: state.y)
            aircraft.zRotation = CGFloat(state.pitch)
            updateShadow(x: state.x, altitude: state.y, hidden: false)
            placePlanningCamera()
            showGhosts(planning: true)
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
        // Pulled far back on a bomb run, the plane is drawn larger so it's
        // still easy to see, as the falling bomb is. Up to three times its
        // size at the widest aiming view; the flight itself doesn't change.
        let boost = mission == .drop && !isReplaying ? 1 + (max(1, cameraNode.xScale * 0.2) - 1) * aimBlend : 1
        if abs(aircraft.xScale - boost) > 0.01 { aircraft.setScale(boost) }
        aircraft.update(elevator: shownElevator, diagnostics: shownDiagnostics)
        updateStallStreaks(diagnostics: shownDiagnostics, state: shownState)
        updateSmoke()
        let shownTime = replayed?.time ?? simTime
        // The bomb and its bang run on the replay's own clock, which goes
        // on past the end of the recording while the smoke clears.
        let clock = isReplaying ? (model?.replayTime ?? 0) : simTime
        let bombAt = showBomb(at: clock)
        let boomTime = isReplaying ? clock - recordingDuration : sinceBoom
        let showBoom = bombExploded && boomTime >= 0
        explosion.isHidden = !showBoom
        if showBoom { explosion.show(at: boomTime) }
        showShed(boomTime: bombExploded ? boomTime : nil, clock: clock)
        let onBomb = bombAt != nil || showBoom
        aircraft.spinPropeller(running: (isRunning || isReplaying) && shownTime < Catalog.motorSeconds,
                               time: shownTime)

        // After a breakup, show the pieces instead of the glider. In the
        // replay they follow the scrubber: whole before the impact, flying
        // apart after it, back together if he scrubs back.
        let debrisTime = isReplaying ? (model?.replayTime ?? 0) - recordingDuration : sinceImpact
        let showDebris = brokeUp && debrisTime >= 0
        let lostToBlast = planeLost && showBoom
        aircraft.isHidden = showDebris || lostToBlast
        // Rattled by the blast: a puff of soot and a wobble.
        if blastEffect == .rattled && showBoom {
            sootPuff.position = position
            sootPuff.show(at: boomTime)
            aircraft.zRotation += CGFloat(0.3 * sin(boomTime * 30) * exp(-3 * boomTime))
        } else {
            sootPuff.isHidden = true
        }
        debris.isHidden = !showDebris
        if showDebris { debris.show(at: debrisTime) }

        // The force arrows end with the flight; the pieces read better alone.
        // On a bomb run they go once the camera leaves the glider for the bomb.
        replayOverlay.isHidden = !isReplaying || showDebris || onBomb

        // Lining up a drop: the layout that fits the plane and the target,
        // eased in and out whichever way the camera is going. A change of
        // layout eases too, so the plane glides to its new place on screen
        // rather than jumping there.
        let aim = aimTarget
        // Once a crash or a bang ends the run, the view lets go quickly, so
        // the wreck or the blast is framed where the camera means it to be.
        let letGo = aim == nil && (bombExploded || planeDown)
        let ease = CGFloat(min(1, frameDT / (letGo ? 0.2 : 0.6)))
        if let aim {
            let goal = aimLayout(aim)
            if aimBlend < 0.01 {
                aimFrame = goal
            } else {
                aimFrame.zoom = goal.zoom
                aimFrame.planeLeft += (goal.planeLeft - aimFrame.planeLeft) * ease
                aimFrame.topLimit += (goal.topLimit - aimFrame.topLimit) * ease
            }
        }
        aimBlend += ((aim != nil ? 1 : 0) - aimBlend) * ease
        if isReplaying && !cameraNode.hasActions() {
            let zoom = replayZoom
            if onBomb, let drop = bombDrop {
                // Pull back from the close-up on the glider to see the bomb's
                // whole fall, and the bang.
                let pull = Self.smoothstep((clock - drop.time) / 0.6)
                let far = showBoom ? max(bombReplayZoom, boomWidthZoom) : bombReplayZoom
                cameraNode.setScale(zoom + (far - zoom) * pull)
            } else {
                let pull = Self.smoothstep(showDebris ? debrisTime / 0.5 : 0)
                cameraNode.setScale(zoom + (zoom * Self.debrisReplayPullBack - zoom) * pull)
            }
        } else if cameraNode.hasActions() {
            // Flying in from the planning view.
        } else if !isReplaying && showDebris {
            let pull = Self.smoothstep(debrisTime / 0.6)
            cameraNode.setScale(zoomAtImpact + (Self.debrisLiveZoom - zoomAtImpact) * pull)
        } else if !isReplaying {
            let altitude: Double
            if showBoom {
                altitude = boomViewHeight
            } else if let bombAt {
                altitude = Units.metres(bombAt.y)
            } else {
                altitude = shownState.y
            }
            var target = targetLiveZoom(altitude: altitude)
            if showBoom { target = max(target, boomWidthZoom) }
            // Lining up a drop: wide enough for the plane and the target.
            if aim != nil { target = max(target, aimFrame.zoom) }
            liveZoom += (target - liveZoom) * CGFloat(min(1, frameDT / Self.liveZoomLag))
            cameraNode.setScale(liveZoom)
        }
        // The camera centres the bomb and the bang rather than leading them.
        let wantLead: CGFloat = onBomb ? 0 : 1
        cameraLead += (wantLead - cameraLead) * CGFloat(min(1, frameDT / 0.6))
        if !cameraNode.hasActions() || isReplaying {
            let focus: CGPoint
            if showBoom {
                focus = boomFocus
            } else if let bombAt {
                focus = bombAt
            } else if showDebris {
                focus = debris.focus(at: debrisTime) ?? position
            } else {
                focus = position
            }
            followCamera(target: focus)
        } else {
            updateScenery()
        }
        showStarFlags(reachedBy: shownState.x)
        updateTargetPointer()
        showGhosts(planning: false)
        // The feet readout: hidden under the end card, which shows the
        // numbers, and in the replay where it would sit on the angle wedge.
        var endCardUp = false
        if case .ended = model?.phase { endCardUp = true }
        hud.showsReadout = !(endCardUp || (isReplaying && hud.readoutStacked))
        // After the camera has moved, so the angle number is kept off the
        // meters where they are this frame.
        if isReplaying { placeAngleLabelClear() }
        if let r = replayed {
            replayOverlay.update(state: r.frame.state, diagnostics: r.frame.diagnostics, elevator: r.elevator)
        }

        updateShadow(x: shownState.x, altitude: max(shownState.y, 0), hidden: showDebris || lostToBlast)
        trail.lineWidth = 2 * cameraNode.xScale

        if !isReplaying && trailPoints.count > 1 {
            let path = CGMutablePath()
            path.addLines(between: trailPoints + [position])
            trail.path = path
        }

        hud.update(altitude: max(shownState.y, 0), distance: max(shownState.x, 0),
                   speed: shownState.speed, stick: shownStick)
    }

    /// Keeps the replay's angle number off the meters and the stick gauge.
    private func placeAngleLabelClear() {
        guard view != nil else { return }
        let blocks: [CGRect?] = [hud.leftBlock, hud.rightBlock, hud.showsReadout ? hud.readoutBlock : nil,
                                 legendFrame, replayBarFrame]
        replayOverlay.avoid = blocks.compactMap { rect -> CGRect? in
            guard let rect, !rect.isEmpty else { return nil }
            let a = convertPoint(fromView: CGPoint(x: rect.minX, y: rect.minY))
            let b = convertPoint(fromView: CGPoint(x: rect.maxX, y: rect.maxY))
            return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))
        }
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

    /// How high the live view takes in once the bomb has gone off: the
    /// fireball, the smoke and the bits of shed going up.
    private var boomViewHeight: Double {
        shedReaction == .none ? 5 : 8
    }

    /// Where the camera looks after the bang: the fireball, or between it
    /// and the shed when the shed is close enough to be part of the show.
    private var boomFocus: CGPoint {
        let fire = explosion.focus
        guard shedReaction != .none else { return fire }
        let shedX = Units.points(boomTargetX ?? stage.targetStartX)
        return CGPoint(x: (fire.x + shedX) / 2, y: max(fire.y, Units.points(2)))
    }

    /// Far enough out that the whole bang fits across the screen, and the
    /// shed with it when it's part of the show: on an upright phone this is
    /// what decides the zoom.
    private var boomWidthZoom: CGFloat {
        var span = 9.0
        if shedReaction != .none {
            span += abs(explosion.groundX - (boomTargetX ?? stage.targetStartX)) + 2 * stage.halfWidth
        }
        let usable = max(size.width - safeInsets.left - safeInsets.right, 1)
        return min(maxZoom, Units.points(span) / usable)
    }

    /// The replay's view of the bomb's fall: far enough out to see where it
    /// was let go, never so far that the bomb is a dot.
    private var bombReplayZoom: CGFloat {
        let release = bombDrop?.path.first?.y ?? 10
        return min(2.2, max(replayZoom * 2, targetLiveZoom(altitude: release * 0.6)))
    }

    private func followCamera(target: CGPoint) {
        var position = cameraTarget(for: target, scale: cameraNode.xScale)
        if aimBlend > 0.001 && !isReplaying {
            // Pinned on whatever the camera follows: the plane while he lines
            // up, then the bomb, the wreck or the bang as it lets go.
            let aim = aimPosition(aimFrame, around: target, scale: cameraNode.xScale)
            position.x += (aim.x - position.x) * aimBlend
            position.y += (aim.y - position.y) * aimBlend
        }
        // A bigger shake when the bomb goes off. Live only.
        if bombExploded && !isReplaying && sinceBoom < Self.boomShakeTime {
            let fade = 1 - sinceBoom / Self.boomShakeTime
            let amount = 16 * fade * fade * Double(cameraNode.xScale)
            position.x += CGFloat(amount * sin(sinceBoom * 67))
            position.y += CGFloat(amount * cos(sinceBoom * 49))
        }
        // The screen shakes for a moment when it breaks up. Live only.
        if brokeUp && !isReplaying && sinceImpact < Self.shakeTime {
            let fade = 1 - sinceImpact / Self.shakeTime
            let amount = 7 * fade * fade * Double(cameraNode.xScale)
            position.x += CGFloat(amount * sin(sinceImpact * 71))
            position.y += CGFloat(amount * cos(sinceImpact * 53))
        }
        cameraNode.position = position
        updateScenery()
    }
    static let shakeTime = 0.5
    static let boomShakeTime = 0.8

    // MARK: - Aiming view

    /// While he lines up a drop, what the camera has to show: the plane and
    /// the target, metres. Nil when there's nothing to aim at: not a bomb
    /// run, the bomb gone, or the target far off or behind.
    private var aimTarget: (planeX: Double, planeY: Double, farX: Double)? {
        guard mission == .drop, isRunning, !isReplaying, bombDrop == nil, !bombExploded, !planeDown else {
            return nil
        }
        let tx = targetX(at: simTime)
        let ahead = tx - state.x
        guard ahead > -stage.halfWidth, ahead < Self.aimRange else { return nil }
        return (state.x, max(state.y, stage.height), tx + stage.halfWidth + 2)
    }

    /// How the aiming view is laid out on screen: where the plane sits
    /// (view points from the left edge, and the highest it may ride) and
    /// the zoom that fits the target in beside it.
    struct AimLayout {
        var zoom: CGFloat
        var planeLeft: CGFloat
        var topLimit: CGFloat
    }

    /// Room the pointer keeps clear at the bottom: the Drop button and the
    /// wind badge.
    private var aimBottomReserve: CGFloat {
        guard let controls = dropControlsFrame else { return safeInsets.bottom + 150 }
        return size.height - controls.minY + 10
    }
    /// The Drop controls sit in the bottom-left corner (a phone on its side,
    /// where height is short), behind where the plane flies. The target is
    /// always ahead of the plane, so it never passes behind them.
    private var dropControlsOnLeft: Bool {
        guard let controls = dropControlsFrame else { return false }
        return controls.maxX < size.width * 0.45
    }
    /// How high the grass sits in the aiming view, from the bottom. With the
    /// Drop controls in the middle (upright, an iPad) it sits just above the
    /// Drop button and the wind badge, so the target never stands behind
    /// them. With them in the bottom-left corner it goes down to the edge.
    private var aimGroundReserve: CGFloat {
        guard let controls = dropControlsFrame else {
            return safeInsets.bottom + (size.height > size.width ? 120 : 10)
        }
        if dropControlsOnLeft { return safeInsets.bottom + 10 }
        return size.height - controls.minY + 8
    }
    /// The Drop button and the wind badge above it, in view coordinates.
    /// Kept after the bomb goes, so the view eases out from where it was.
    var dropControlsFrame: CGRect?

    /// The plane has to stay clear of the meters in the top left. Either it
    /// rides under them near the left edge or beside them and as high as it
    /// likes. Whichever needs the closer zoom to fit the plane and the target
    /// wins, so the plane is as big as it can be; at the zoom limit that's
    /// still the one that comes nearest to fitting. With the Drop controls in
    /// the bottom-left corner, the plane stays to the right of them.
    private func aimLayout(_ aim: (planeX: Double, planeY: Double, farX: Double)) -> AimLayout {
        let meters = hud.leftBlock
        let groundY = size.height - aimGroundReserve
        let right = size.width - safeInsets.right - 20
        let needW = Units.points(max(aim.farX - aim.planeX, 1))
        let needH = Units.points(aim.planeY + 2)
        let leftmost = max(safeInsets.left + 40, dropControlsOnLeft ? (dropControlsFrame?.maxX ?? 0) + 30 : 0)
        let candidates = [
            AimLayout(zoom: 0, planeLeft: leftmost, topLimit: meters.maxY + 24),
            AimLayout(zoom: 0, planeLeft: max(leftmost, meters.maxX + 30), topLimit: safeInsets.top + 30)
        ]
        var best: AimLayout?
        var bestNeed = CGFloat.infinity
        for var c in candidates {
            let w = right - c.planeLeft, h = groundY - c.topLimit
            guard w > 60, h > 60 else { continue }
            let need = max(1, needW / w, needH / h)
            c.zoom = min(Self.aimMaxZoom, need)
            if need < bestNeed - 0.01 { best = c; bestNeed = need }
        }
        return best ?? AimLayout(zoom: Self.aimMaxZoom, planeLeft: right * 0.15, topLimit: safeInsets.top + 30)
    }

    /// Where the camera sits for that layout at this zoom: what it follows
    /// (the plane, while he lines up) at its place on the left, the grass
    /// near the bottom, unless that would lift it above its limit; then it
    /// wins and the grass drops.
    private func aimPosition(_ layout: AimLayout, around focus: CGPoint, scale: CGFloat) -> CGPoint {
        let x = focus.x - (layout.planeLeft - size.width / 2) * scale
        let groundBased = ((size.height - aimGroundReserve) - size.height / 2) * scale
        let planeTop = focus.y + Units.points(1)
        let planeBased = planeTop - (size.height / 2 - layout.topLimit) * scale
        return CGPoint(x: x, y: max(groundBased, planeBased))
    }

    /// The pointer at the edge of the screen while the target is out of
    /// view, with how far ahead it is.
    private func updateTargetPointer() {
        // Only while he's lining up: once the bomb is away the camera follows it.
        guard mission == .drop, isRunning, !isReplaying, bombDrop == nil, !bombExploded, !planeDown else {
            targetPointer.isHidden = true
            return
        }
        let scale = cameraNode.xScale
        let tx = targetX(at: simTime)
        // Once he's past it, there's nothing ahead to point at.
        guard tx - state.x > -stage.halfWidth else {
            targetPointer.isHidden = true
            return
        }
        let world = CGPoint(x: Units.points(tx), y: Units.points(stage.height / 2))
        let p = CGPoint(x: (world.x - cameraNode.position.x) / scale, y: (world.y - cameraNode.position.y) / scale)
        // In view: the whole target inside the safe area, and not behind
        // the Drop controls.
        let edgeL = -size.width / 2 + safeInsets.left, edgeR = size.width / 2 - safeInsets.right
        let edgeB = -size.height / 2 + safeInsets.bottom, edgeT = size.height / 2 - safeInsets.top
        let half = Units.points(stage.halfWidth) / scale
        var inView = p.x - half > edgeL && p.x + half < edgeR && p.y > edgeB + 10 && p.y < edgeT - 10
        if inView, let controls = dropControlsFrame {
            let hidden = CGRect(x: controls.minX - size.width / 2, y: size.height / 2 - controls.maxY,
                                width: controls.width, height: controls.height)
            if hidden.contains(p) { inView = false }
        }
        targetPointer.isHidden = inView
        guard !inView else { return }
        // Where the pointer may sit: clear of the stick gauge down the
        // right side (with room for the arrow's tip), and above the Drop
        // button and the wind badge.
        let left = edgeL + 46, right = edgeR - 150
        let bottom = -size.height / 2 + aimBottomReserve + 10, top = edgeT - 46
        let clamped = CGPoint(x: min(max(p.x, left), right), y: min(max(p.y, bottom), top))
        targetPointer.position = clamped
        targetPointer.point(angle: atan2(p.y - clamped.y, p.x - clamped.x),
                            name: stage.targetName, feetAhead: Feet.fromMetres(tx - state.x))
    }

    private func cameraTarget(for target: CGPoint, scale: CGFloat) -> CGPoint {
        // Plane a little left of centre so there's room to see where it's going;
        // keep the ground in the bottom of the frame when it's low. In the
        // replay the arrows reach all round the plane, so centre it.
        let lead: CGFloat = isReplaying ? 0 : Self.liveLead * cameraLead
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
        scenery.setPostLabelScale(scale)
        // The ground line on screen, for the far hills to stand on.
        let groundY = (0 - cameraNode.position.y) / scale
        backdrop.update(cameraX: cameraNode.position.x, groundY: groundY, zoom: scale, size: size)
    }

    // MARK: - Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let view else { return }
        // On the planning screen the hangar does the work; the scene only
        // takes the stick in flight.
        guard !isReplaying, !isPlanning || planNode.isHidden else { return }
        touchStartY = touch.location(in: view).y
        touchStick = 0
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let view, let start = touchStartY else { return }
        // UIKit y grows downward; dragging up is pulling back.
        touchStick = PitchControl.stick(forDrag: Double(start - touch.location(in: view).y))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchStartY = nil
        touchStick = 0
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchStartY = nil
        touchStick = 0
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
    var replayDuration: Double {
        recordingDuration + (brokeUp ? DebrisNode.duration : 0) + (bombExploded ? ExplosionNode.duration : 0)
    }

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
        // Zoomed in this far the distance tags would sit on the meters.
        scenery.showsPostLabels = false
        trail.isHidden = true
        flightPath.isHidden = false
        replayOverlay.isHidden = false
        replayOverlay.zoom = replayZoom
        buildFlightPath()
        cameraNode.run(.scale(to: replayZoom, duration: 0.35))
    }

    func exitReplay() {
        guard isReplaying else { return }
        isReplaying = false
        trail.isHidden = false
        flightPath.isHidden = true
        replayOverlay.isHidden = true
        replayOverlay.avoid = []
        scenery.showsPostLabels = true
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
