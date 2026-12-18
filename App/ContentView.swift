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
            VStack {
                Spacer()
                BigButton(title: "Throw it", systemImage: "paperplane.fill") {
                    model.launch()
                }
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
            model.launch()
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
