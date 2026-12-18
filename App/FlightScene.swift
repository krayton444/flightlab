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
    let airframe = Catalog.referenceGlider()
    private(set) lazy var simulator = Simulator(airframe: airframe)
    private(set) var state = FlightState.launched(
        from: 0, FlightScene.launchAltitude, speed: FlightScene.launchSpeed, angle: 0)
    private(set) var lastFrame: SimulationFrame?
    private(set) var simTime = 0.0
    private(set) var isRunning = false
    private var accumulator = 0.0
    private var stepCount = 0
    /// Every step of the current flight, for the demo CSV.
    private(set) var flightLog: [FlightLogRow] = []
    private var lastUpdateTime: TimeInterval?

    // Input
    private var autopilot: Autopilot?
    private var touchStartY: CGFloat?
    private var touchStick = 0.0
    private(set) var stick = 0.0
    private(set) var elevator = 0.0

    // Nodes
    private let cameraNode = SKCameraNode()
    /// Child of the camera that cancels its zoom, so screen-space things
    /// (sky, HUD) stay put when the camera scales.
    private let screenNode = SKNode()
    private let sky = SKSpriteNode()
    private let hud = HUDNode()
    private let scenery = SceneryNode()
    private let trail = SKShapeNode()
    private var trailPoints: [CGPoint] = []
    private lazy var aircraft = AircraftNode(airframe: airframe)
    private var isSetUp = false

    // Stall speed of the wing, for the speed meter's warning band.
    private lazy var stallSpeed: Double = {
        guard let wing = airframe.panels.first(where: { $0.role == .wing }) else { return 0 }
        let clMax = wing.liftSlope * wing.stallAngle
        return (2 * airframe.wingLoading / (Physics.airDensity * clMax)).squareRoot()
    }()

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

        trail.strokeColor = SKColor(white: 1, alpha: 0.55)
        trail.lineWidth = 2
        trail.lineCap = .round
        trail.zPosition = 5
        addChild(trail)

        aircraft.zPosition = 10
        addChild(aircraft)

        hud.configure(maxAltitude: Self.launchAltitude + 8, maxSpeed: 22, stallSpeed: stallSpeed)
        layoutScreen()
        resetToLaunch()
        render()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        if isSetUp { layoutScreen() }
    }

    private func layoutScreen() {
        sky.texture = SKTexture(image: Self.skyImage(size: size))
        sky.size = size
        hud.layout(in: size)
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
        self.autopilot = autopilot
        resetToLaunch()
        isRunning = true
    }

    private func resetToLaunch() {
        state = FlightState.launched(from: 0, Self.launchAltitude, speed: Self.launchSpeed, angle: 0)
        lastFrame = nil
        simTime = 0
        accumulator = 0
        stepCount = 0
        flightLog.removeAll(keepingCapacity: true)
        elevator = 0
        stick = 0
        touchStick = 0
        touchStartY = nil
        trailPoints.removeAll()
        trail.path = nil
        aircraft.clearCrash()
    }

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdateTime.map { min(max(currentTime - $0, 0), 1.0 / 15.0) } ?? 0
        lastUpdateTime = currentTime

        model?.demo?.tick(dt)
        if isRunning { advance(by: dt) }
        render()
    }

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
            flightLog.append(FlightLogRow(time: simTime, frame: frame, stick: stick, elevator: elevator))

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
        if !gentle { aircraft.runCrashPuff() }
        endFlight(gentle ? .landed : .crashed)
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
        let position = Units.point(x: state.x, y: max(state.y, 0))
        aircraft.position = position
        aircraft.zRotation = CGFloat(state.pitch)
        aircraft.update(elevator: elevator, diagnostics: lastFrame?.diagnostics)

        followCamera(target: position)

        if trailPoints.count > 1 {
            let path = CGMutablePath()
            path.addLines(between: trailPoints + [position])
            trail.path = path
        }

        hud.update(altitude: max(state.y, 0), speed: state.speed, stick: stick)
    }

    private func followCamera(target: CGPoint) {
        let scale = cameraNode.xScale
        screenNode.setScale(1 / scale)
        // Plane a little left of centre so there's room to see where it's going;
        // keep the ground in the bottom of the frame when it's low.
        let x = target.x + size.width * 0.15 * scale
        let lowest = size.height * 0.32 * scale
        cameraNode.position = CGPoint(x: x, y: max(target.y, lowest))

        let halfWidth = Units.metres(size.width * 0.5 * scale)
        let cx = Units.metres(cameraNode.position.x)
        scenery.update(visibleFrom: cx - halfWidth, to: cx + halfWidth)
    }

    // MARK: - Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let view else { return }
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
}
