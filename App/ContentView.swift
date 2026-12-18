import SwiftUI
import SpriteKit

struct ContentView: View {
    let model: GameModel

    var body: some View {
        ZStack {
            SpriteView(
                scene: model.scene,
                preferredFramesPerSecond: 60,
                options: [.ignoresSiblingOrder]
            )
            .ignoresSafeArea()

            overlay
                .animation(.easeOut(duration: 0.2), value: model.phase)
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
                .padding(.bottom, 48)
            }
        case .flying:
            EmptyView()
        case .ended(let outcome):
            VStack(spacing: 20) {
                Text(outcome == .landed ? "Landed" : "Crashed")
                    .font(.system(size: 44, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
                HStack(spacing: 16) {
                    BigButton(title: "Watch replay", systemImage: "play.circle.fill", colour: .blue) {
                        model.openReplay()
                    }
                    BigButton(title: "Fly again", systemImage: "arrow.counterclockwise") {
                        model.launch()
                    }
                }
            }
            .padding(32)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28))
            .transition(.scale(scale: 0.9).combined(with: .opacity))
        case .replay:
            ReplayControls(model: model)
        }
    }
}

struct BigButton: View {
    let title: String
    let systemImage: String
    var colour: Color = .orange
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .padding(.horizontal, 32)
                .padding(.vertical, 16)
                .foregroundStyle(.white)
                .background(colour, in: Capsule())
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
    }
}
