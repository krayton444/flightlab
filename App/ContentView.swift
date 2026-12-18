import SwiftUI
import SpriteKit
import FlightCore

struct ContentView: View {
    let model: GameModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// iPhone in either orientation. The iPad keeps the original, larger
    /// layout; a phone gets smaller type and controls that wrap or stack.
    private var isCompact: Bool {
        horizontalSizeClass == .compact || verticalSizeClass == .compact
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                SpriteView(
                    scene: model.scene,
                    preferredFramesPerSecond: 60,
                    options: [.ignoresSiblingOrder]
                )
                .ignoresSafeArea()

                // SwiftUI keeps these inside the safe area: clear of the
                // camera cutout, the rounded corners and the home indicator.
                overlay
                    .animation(.easeOut(duration: 0.2), value: model.phase)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .environment(\.compactLayout, isCompact)
            // The SpriteKit scene draws edge to edge, so it is told where the
            // safe area is and lays its meters out inside it.
            .onChange(of: geo.safeAreaInsets, initial: true) { _, insets in
                model.scene.safeInsets = UIEdgeInsets(
                    top: insets.top, left: insets.leading, bottom: insets.bottom, right: insets.trailing)
            }
        }
    }

    private var hangar: some View {
        HangarPanel(model: model)
            .frame(width: isCompact ? 300 : 360)
    }

    private var throwButton: some View {
        BigButton(title: "Throw it", systemImage: "paperplane.fill") {
            model.launch()
        }
        .disabled(!model.canThrow)
        .opacity(model.canThrow ? 1 : 0.4)
    }

    @ViewBuilder
    private var overlay: some View {
        switch model.phase {
        case .ready:
            // Planning: the whole course, his line, and Throw once there is
            // one. No skipping the guess on the first throw.
            VStack {
                Label("Draw where it'll fly", systemImage: "hand.draw.fill")
                    .font(.system(size: isCompact ? 17 : 21, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Color.orange.opacity(0.85), in: Capsule())
                    .padding(.top, isCompact ? 10 : 24)
                Spacer()
                // The hangar beside Throw where there's room, above it on a
                // phone held upright.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .bottom, spacing: 20) { hangar; throwButton }
                    VStack(spacing: 12) { hangar; throwButton }
                }
                .padding(.horizontal, 16)
                .reportFrame { model.scene.planningPanelFrame = $0 }
                .padding(.bottom, isCompact ? 16 : 40)
            }
        case .flying:
            EmptyView()
        case .ended(let outcome):
            EndCard(model: model, outcome: outcome)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
        case .replay:
            ReplayControls(model: model)
        }
    }
}

/// The hangar (M4): where the lead weight sits, the glider balanced on it,
/// and how steady that makes it. No numbers: the seesaw shows the balance
/// point moving, the meter shows how much stability is left.
struct HangarPanel: View {
    @Bindable var model: GameModel
    @Environment(\.compactLayout) private var compact

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            BalanceView(centreOfGravity: model.ballast)
                .frame(height: compact ? 46 : 58)
            BallastTrack(value: $model.ballast)
                .frame(height: 30)
            HStack(spacing: 10) {
                StabilityMeter(fraction: model.stabilityFraction, stability: model.stability)
                    .frame(height: 12)
                Text(Self.word(for: model.stability))
                    .font(.system(size: compact ? 14 : 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(Self.colour(for: model.stability))
                    .frame(width: compact ? 66 : 76, alignment: .leading)
            }
        }
        .padding(compact ? 10 : 14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }

    static func word(for stability: Ballast.Stability) -> String {
        switch stability {
        case .steady: "Steady"
        case .twitchy: "Wobbly"
        case .tumbles: "Tumbles"
        }
    }

    static func colour(for stability: Ballast.Stability) -> Color {
        switch stability {
        case .steady: .green
        case .twitchy: .orange
        case .tumbles: .red
        }
    }
}

/// The glider side on, nose right, balanced on a triangle under its centre
/// of gravity, with the lead block where it has to be and a blue diamond at
/// the neutral point. The gap between triangle and diamond is the margin.
struct BalanceView: View {
    let centreOfGravity: Double

    /// Body x shown, tail to nose.
    static let minX = -0.82, maxX = 0.36

    var body: some View {
        // Canvas draws off the main actor, so it gets plain copies.
        let minX = Self.minX, maxX = Self.maxX
        let centreOfGravity = centreOfGravity
        return Canvas { context, size in
            let w = Double(size.width), h = Double(size.height)
            func x(_ body: Double) -> Double { (body - minX) / (maxX - minX) * w }
            let axisY = h * 0.42
            let unit = w / (maxX - minX)   // points per metre
            let airframe = Catalog.referenceGlider(centreOfGravityX: centreOfGravity)
            let ink = Color.white

            // Fuselage, wing and tail.
            var hull = Path()
            hull.addRoundedRect(in: CGRect(x: x(-0.70), y: axisY - 0.02 * unit, width: 1.0 * unit, height: 0.04 * unit),
                                cornerSize: CGSize(width: 0.02 * unit, height: 0.02 * unit))
            context.fill(hull, with: .color(ink.opacity(0.85)))
            let wing = Path(CGRect(x: x(-0.08), y: axisY - 0.045 * unit, width: 0.24 * unit, height: 0.02 * unit))
            context.fill(wing, with: .color(ink))
            var fin = Path()
            fin.move(to: CGPoint(x: x(-0.70), y: axisY))
            fin.addLine(to: CGPoint(x: x(-0.78), y: axisY - 0.14 * unit))
            fin.addLine(to: CGPoint(x: x(-0.66), y: axisY - 0.14 * unit))
            fin.addLine(to: CGPoint(x: x(-0.60), y: axisY))
            fin.closeSubpath()
            context.fill(fin, with: .color(ink.opacity(0.85)))

            // The lead block.
            let lead = Ballast.weightX(forCentreOfGravity: centreOfGravity)
            let block = Path(roundedRect: CGRect(x: x(lead) - 0.035 * unit, y: axisY - 0.03 * unit,
                                                 width: 0.07 * unit, height: 0.06 * unit),
                             cornerRadius: 2)
            context.fill(block, with: .color(Color(white: 0.3)))
            context.stroke(block, with: .color(.black), lineWidth: 1)

            // Neutral point: a blue diamond on the axis.
            let np = x(airframe.neutralPointX)
            var diamond = Path()
            diamond.move(to: CGPoint(x: np, y: axisY - 7))
            diamond.addLine(to: CGPoint(x: np + 5, y: axisY))
            diamond.addLine(to: CGPoint(x: np, y: axisY + 7))
            diamond.addLine(to: CGPoint(x: np - 5, y: axisY))
            diamond.closeSubpath()
            context.fill(diamond, with: .color(Color(red: 0.1, green: 0.35, blue: 0.95)))
            context.stroke(diamond, with: .color(.white), lineWidth: 1)

            // Fulcrum under the centre of gravity, on the floor line.
            let cg = x(centreOfGravity)
            var fulcrum = Path()
            fulcrum.move(to: CGPoint(x: cg, y: axisY + 0.03 * unit))
            fulcrum.addLine(to: CGPoint(x: cg - 9, y: h - 2))
            fulcrum.addLine(to: CGPoint(x: cg + 9, y: h - 2))
            fulcrum.closeSubpath()
            context.fill(fulcrum, with: .color(.orange))
            var floor = Path()
            floor.move(to: CGPoint(x: 0, y: h - 1))
            floor.addLine(to: CGPoint(x: w, y: h - 1))
            context.stroke(floor, with: .color(ink.opacity(0.4)), lineWidth: 2)
        }
        .accessibilityLabel("Glider balanced on its centre of gravity")
    }
}

/// The ballast slider: drag right to move the lead toward the nose. The
/// band where it porpoises is orange and where it tumbles is red; neither is
/// blocked, because finding the cliff is the lesson.
struct BallastTrack: View {
    @Binding var value: Double

    private static let range = Catalog.ballastRange

    private static func fraction(_ v: Double) -> Double {
        (v - range.lowerBound) / (range.upperBound - range.lowerBound)
    }

    var body: some View {
        GeometryReader { geo in
            let thumb = 26.0
            let inset = thumb / 2
            let usable = max(Double(geo.size.width) - thumb, 1)
            let mid = Double(geo.size.height) / 2
            let tumble = Self.fraction(Catalog.ballastDepartureThreshold) * usable
            let wobble = Self.fraction(GameModel.porpoiseThreshold) * usable
            ZStack(alignment: .topLeading) {
                Capsule().fill(Color.white.opacity(0.35))
                    .frame(width: geo.size.width, height: 8)
                    .offset(y: mid - 4)
                Rectangle().fill(Color.red.opacity(0.8))
                    .frame(width: inset + tumble, height: 8)
                    .clipShape(.rect(topLeadingRadius: 4, bottomLeadingRadius: 4))
                    .offset(y: mid - 4)
                Rectangle().fill(Color.orange.opacity(0.8))
                    .frame(width: wobble - tumble, height: 8)
                    .offset(x: inset + tumble, y: mid - 4)
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(white: 0.3))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white, lineWidth: 2))
                    .frame(width: thumb, height: thumb * 0.8)
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                    .offset(x: Self.fraction(value) * usable, y: mid - thumb * 0.4)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let f = min(1, max(0, (Double(drag.location.x) - inset) / usable))
                value = Self.range.lowerBound + f * (Self.range.upperBound - Self.range.lowerBound)
            })
        }
        .accessibilityElement()
        .accessibilityLabel("Lead weight")
        .accessibilityValue(value > GameModel.porpoiseThreshold ? "toward the nose" : "toward the tail")
        .accessibilityAdjustableAction { direction in
            let step = 0.005
            switch direction {
            case .increment: value = min(Self.range.upperBound, value + step)
            case .decrement: value = max(Self.range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }
}

/// How much stability is left, as a bar coloured like the slider's bands.
struct StabilityMeter: View {
    let fraction: Double
    let stability: Ballast.Stability

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.3))
                Capsule().fill(HangarPanel.colour(for: stability))
                    .frame(width: max(8, geo.size.width * fraction))
            }
        }
        .animation(.easeOut(duration: 0.15), value: fraction)
    }
}

/// "Landed" or "Crashed", with the two ways on.
private struct EndCard: View {
    let model: GameModel
    let outcome: GameModel.Outcome
    @Environment(\.compactLayout) private var compact

    var body: some View {
        VStack(spacing: compact ? 14 : 20) {
            Text(outcome == .landed ? "Landed" : "Crashed")
                .font(.system(size: compact ? 34 : 44, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
            if let result = model.lastResult {
                GuessComparison(result: result)
                    .frame(maxWidth: compact ? 320 : 440)
                    .frame(height: compact ? 74 : 104)
                StarRow(stars: result.stars, size: compact ? 30 : 38)
            }
            // Side by side when they fit; otherwise one above the other, each
            // a full-width capsule, so a label is never broken across lines.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { buttons(stretch: false) }
                VStack(spacing: 12) { buttons(stretch: true) }
                    .frame(maxWidth: 300)
            }
        }
        .padding(compact ? 20 : 32)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 24 : 28))
        .padding(.horizontal, 16)
        .reportFrame { model.scene.endCardFrame = $0 }
        .onDisappear { model.scene.endCardFrame = nil }
    }

    @ViewBuilder
    private func buttons(stretch: Bool) -> some View {
        BigButton(title: "Watch replay", systemImage: "play.circle.fill", colour: .blue, stretch: stretch) {
            model.openReplay()
        }
        BigButton(title: "Fly again", systemImage: "arrow.counterclockwise", stretch: stretch) {
            model.plan()
        }
    }
}

/// His guess against what happened, the whole flight at a glance: the
/// flown path in white, his guess dashed in orange, and the space between
/// them filled, green when they're close and red when they're far apart.
/// Heights are stretched three times over distances so a 378 m glide from
/// a 30 m cliff isn't a flat line; both paths get the same stretch.
struct GuessComparison: View {
    let result: PredictionResult

    var body: some View {
        Canvas { ctx, size in
            let maxX = max(result.flown.last?.x ?? 1, result.predicted.last?.x ?? 1, 50) * 1.04
            let maxY = max((result.flown + result.predicted).map(\.y).max() ?? 30, 30) * 1.1
            // Uniform scale, then heights stretched up to 3x if there's room.
            let width = Double(size.width), height = Double(size.height)
            let sx = width / maxX
            let sy = min(sx * 3, height / maxY)
            func pt(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: x * sx, y: height - y * sy)
            }
            func line(_ path: [PathPoint]) -> Path {
                Path { p in p.addLines(path.map { pt($0.x, $0.y) }) }
            }
            // Ground and cliff.
            ctx.fill(Path(CGRect(x: 0, y: size.height - 3, width: size.width, height: 3)),
                     with: .color(Color(red: 0.30, green: 0.52, blue: 0.22)))
            // The gap between the two.
            let n = 120
            var gap = Path()
            var top: [CGPoint] = [], bottom: [CGPoint] = []
            for i in 0...n {
                let x = maxX * Double(i) / Double(n)
                let a = PathMath.height(of: result.flown, at: x)
                let b = PathMath.height(of: result.predicted, at: x)
                top.append(pt(x, max(a, b)))
                bottom.append(pt(x, min(a, b)))
            }
            gap.addLines(top + bottom.reversed())
            gap.closeSubpath()
            ctx.fill(gap, with: .color(StarRow.colour(for: result.stars).opacity(0.45)))
            ctx.stroke(line(result.flown), with: .color(.white),
                       style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            ctx.stroke(line(result.predicted), with: .color(.orange),
                       style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [8, 5]))
        }
        .padding(8)
        .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Three stars for how close the guess was. They pop in one at a time; the
/// ones he didn't get stay as grey outlines.
struct StarRow: View {
    let stars: Int
    var size: CGFloat = 38
    @State private var shown = 0

    static func colour(for stars: Int) -> Color {
        switch stars {
        case 3: Color(red: 0.25, green: 0.80, blue: 0.35)
        case 2: Color(red: 0.70, green: 0.82, blue: 0.20)
        case 1: Color(red: 1.0, green: 0.60, blue: 0.12)
        default: Color(red: 0.93, green: 0.20, blue: 0.15)
        }
    }

    var body: some View {
        HStack(spacing: size * 0.3) {
            ForEach(0..<3, id: \.self) { i in
                let earned = i < stars
                Image(systemName: earned ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(earned ? Color.yellow : Color.white.opacity(0.45))
                    .shadow(color: earned ? .orange.opacity(0.8) : .clear, radius: 6)
                    .scaleEffect(earned ? (i < shown ? 1 : 0.2) : 1)
                    .opacity(earned ? (i < shown ? 1 : 0) : 1)
            }
        }
        .task(id: stars) {
            shown = 0
            for i in 1...max(stars, 1) {
                try? await Task.sleep(for: .milliseconds(260))
                withAnimation(.spring(response: 0.35, dampingFraction: 0.45)) { shown = i }
            }
        }
    }
}

struct BigButton: View {
    let title: String
    let systemImage: String
    var colour: Color = .orange
    /// Fill the width offered, for buttons stacked in a column.
    var stretch = false
    let action: () -> Void
    @Environment(\.compactLayout) private var compact

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: compact ? 21 : 26, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: !stretch, vertical: false)
                .frame(maxWidth: stretch ? .infinity : nil)
                .padding(.horizontal, compact ? 22 : 32)
                .padding(.vertical, compact ? 13 : 16)
                .foregroundStyle(.white)
                .background(colour, in: Capsule())
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
    }
}

private struct CompactLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True on an iPhone, where the overlays use their smaller layout.
    var compactLayout: Bool {
        get { self[CompactLayoutKey.self] }
        set { self[CompactLayoutKey.self] = newValue }
    }
}

extension View {
    /// Calls `action` with this view's frame in screen points (origin top
    /// left), which is also the SpriteKit view's coordinate space, so the
    /// scene can keep its meters out from under the overlay.
    func reportFrame(_ action: @escaping (CGRect) -> Void) -> some View {
        background {
            GeometryReader { geo in
                Color.clear.onChange(of: geo.frame(in: .global), initial: true) { _, frame in
                    action(frame)
                }
            }
        }
    }
}
