import SwiftUI

/// Quarter-speed playback controls and a key to the arrows.
struct ReplayControls: View {
    @Bindable var model: GameModel

    var body: some View {
        VStack {
            ArrowKey()
                .padding(.top, 20)
            Spacer()
            HStack(spacing: 18) {
                Button {
                    model.toggleReplayPlaying()
                } label: {
                    Image(systemName: model.isReplayPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .frame(width: 64, height: 64)
                        .foregroundStyle(.white)
                        .background(Color.blue, in: Circle())
                }
                .buttonStyle(.plain)

                Scrubber(model: model)

                Text("¼ speed")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                BigButton(title: "Fly again", systemImage: "arrow.counterclockwise") {
                    model.launch()
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
    }
}

/// Slider over the flight's timeline, with the stretches where the wing was
/// stalled marked in red so he can jump straight to them.
private struct Scrubber: View {
    @Bindable var model: GameModel
    private let inset: CGFloat = 14

    var body: some View {
        Slider(
            value: $model.replayTime,
            in: 0 ... max(model.replayDuration, 0.01),
            onEditingChanged: { editing in
                if editing { model.isReplayPlaying = false }
            }
        )
        .tint(.blue)
        .background(alignment: .center) {
            GeometryReader { geo in
                let width = geo.size.width - inset * 2
                ForEach(Array(model.stallIntervals.enumerated()), id: \.offset) { _, interval in
                    let x0 = interval.lowerBound / max(model.replayDuration, 0.01) * width
                    let x1 = interval.upperBound / max(model.replayDuration, 0.01) * width
                    Capsule()
                        .fill(Color.red)
                        .frame(width: max(x1 - x0, 4), height: 10)
                        .position(x: inset + (x0 + x1) / 2, y: geo.size.height / 2)
                }
            }
        }
        .frame(minWidth: 300)
    }
}

/// What each mark means, in his words rather than ours.
private struct ArrowKey: View {
    var body: some View {
        HStack(spacing: 18) {
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.velocityColour), symbol: "arrow.right", text: "air flow")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.chordColour), symbol: "line.diagonal", text: "wing line")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.attachedGreen), symbol: "triangle.fill", text: "angle of attack")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.liftColour), symbol: "arrow.up", text: "lift")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.dragColour), symbol: "arrow.left", text: "drag")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.weightColour), symbol: "arrow.down", text: "weight")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.stallRed), symbol: "exclamationmark.triangle.fill", text: "stalled")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
    }
}

private struct KeyItem: View {
    let colour: Color
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(colour)
            Text(text)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
        }
    }
}
