import SwiftUI
import SpriteKit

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
                BigButton(title: "Throw it", systemImage: "paperplane.fill") {
                    model.launch()
                }
                .disabled(!model.canThrow)
                .opacity(model.canThrow ? 1 : 0.4)
                .padding(.bottom, isCompact ? 24 : 48)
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
