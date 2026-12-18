import SwiftUI

/// Quarter-speed playback controls and a key to the arrows.
struct ReplayControls: View {
    @Bindable var model: GameModel
    @Environment(\.compactLayout) private var compact

    var body: some View {
        GeometryReader { geo in
            // One row when there is room (iPad, iPhone on its side); on an
            // upright phone the speed label and Fly again go on a second row.
            let singleRow = geo.size.width >= (compact ? 600 : 700)
            VStack(spacing: 0) {
                ArrowKey(showGuess: model.lastResult != nil)
                    .padding(.horizontal, 16)
                    .padding(.top, compact ? 8 : 20)
                    .reportFrame { model.scene.legendFrame = $0 }
                Spacer(minLength: 0)
                controls(singleRow: singleRow)
                    .padding(.horizontal, compact ? 16 : 24)
                    .padding(.vertical, compact ? 10 : 14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 20 : 24))
                    .padding(.horizontal, compact ? 12 : 24)
                    .padding(.bottom, compact ? 8 : 20)
                    .reportFrame { model.scene.replayBarFrame = $0 }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .onDisappear {
            model.scene.legendFrame = nil
            model.scene.replayBarFrame = nil
        }
    }

    @ViewBuilder
    private func controls(singleRow: Bool) -> some View {
        if singleRow {
            HStack(spacing: compact ? 12 : 18) {
                playButton
                Scrubber(model: model)
                speedLabel
                flyAgain
            }
        } else {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    playButton
                    Scrubber(model: model)
                }
                HStack {
                    speedLabel
                    Spacer(minLength: 12)
                    flyAgain
                }
            }
        }
    }

    private var playButton: some View {
        Button {
            model.toggleReplayPlaying()
        } label: {
            Image(systemName: model.isReplayPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: compact ? 24 : 30, weight: .bold))
                .frame(width: compact ? 52 : 64, height: compact ? 52 : 64)
                .foregroundStyle(.white)
                .background(Color.blue, in: Circle())
        }
        .buttonStyle(.plain)
    }

    private var speedLabel: some View {
        Text("¼ speed")
            .font(.system(size: compact ? 15 : 17, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
    }

    private var flyAgain: some View {
        BigButton(title: "Fly again", systemImage: "arrow.counterclockwise") {
            model.plan()
        }
        .fixedSize()
    }
}

/// Slider over the flight's timeline, with the stretches where the wing was
/// stalled marked in red so he can jump straight to them.
private struct Scrubber: View {
    @Bindable var model: GameModel
    @Environment(\.compactLayout) private var compact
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
        .frame(minWidth: compact ? 160 : 300)
    }
}

/// What each mark means, in his words rather than ours. One row on an iPad;
/// on a phone the items wrap onto as many rows as the width needs, and an
/// item is never split.
private struct ArrowKey: View {
    var showGuess = false
    @Environment(\.compactLayout) private var compact

    var body: some View {
        FlowLayout(spacing: compact ? 14 : 18, lineSpacing: 8) {
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.velocityColour), symbol: "arrow.right", text: "air flow")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.chordColour), symbol: "line.diagonal", text: "wing line")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.attachedGreen), symbol: "triangle.fill", text: "angle of attack")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.liftColour), symbol: "arrow.up", text: "lift")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.dragColour), symbol: "arrow.left", text: "drag")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.weightColour), symbol: "arrow.down", text: "weight")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.stallRed), symbol: "exclamationmark.triangle.fill", text: "stalled")
            KeyItem(colour: .white, symbol: "circle.lefthalf.filled", text: "balance point")
            KeyItem(colour: Color(uiColor: ReplayOverlayNode.neutralPointBlue), symbol: "diamond.fill", text: "neutral point")
            if showGuess {
                KeyItem(colour: Color(uiColor: FlightScene.guessColour), symbol: "flag.fill", text: "your guess")
            }
        }
        .padding(.horizontal, compact ? 14 : 18)
        .padding(.vertical, compact ? 8 : 10)
        // Rounded to a capsule when it is one row, a card when it wraps.
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 18 : 22, style: .continuous))
    }
}

private struct KeyItem: View {
    let colour: Color
    let symbol: String
    let text: String
    @Environment(\.compactLayout) private var compact

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: compact ? 14 : 15, weight: .heavy))
                .foregroundStyle(colour)
            Text(text)
                .font(.system(size: compact ? 14 : 15, weight: .semibold, design: .rounded))
                .lineLimit(1)
        }
        .fixedSize()
    }
}

/// Lays its children out left to right, starting a new centred row whenever
/// the next child would not fit. Children keep their natural size.
struct FlowLayout: Layout {
    var spacing: CGFloat = 16
    var lineSpacing: CGFloat = 8

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(for subviews: Subviews, maxWidth: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for (i, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if !current.indices.isEmpty && needed > maxWidth {
                rows.append(current)
                current = Row()
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(i)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, maxWidth: proposal.width ?? .infinity)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, maxWidth: bounds.width) {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                                  anchor: .topLeading, proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }
}
