import SwiftUI
import FlightCore

/// The bomb run's stages, on the planning screen: a button for each, its
/// best stars under it, and a lock on the ones he hasn't opened yet. Under
/// them, what this stage is about, and the wind when there is one.
struct BombStageBar: View {
    let model: GameModel
    @Environment(\.compactLayout) private var compact

    var body: some View {
        VStack(spacing: compact ? 6 : 10) {
            HStack(spacing: compact ? 6 : 10) {
                ForEach(BombStage.all) { stage in
                    stageButton(stage)
                }
            }
            Text(lessonLine)
                .font(.system(size: compact ? 13 : 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(.black.opacity(0.4), in: Capsule())
        }
    }

    private var lessonLine: String {
        let stage = model.currentStage
        var line = stage.lesson
        if stage.hasWind {
            line += model.nextWind > 0 ? ". This throw: tailwind \u{2192}" : ". This throw: headwind \u{2190}"
        }
        return line
    }

    private func stageButton(_ stage: BombStage) -> some View {
        let open = model.stageProgress.isUnlocked(stage.number)
        let chosen = model.bombStage == stage.number
        let stars = model.stageProgress.stars(for: stage.number)
        return Button {
            model.chooseStage(stage.number)
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 3) {
                    if !open {
                        Image(systemName: "lock.fill")
                            .font(.system(size: compact ? 10 : 13, weight: .bold))
                    }
                    Text("\(stage.number)")
                        .font(.system(size: compact ? 15 : 19, weight: .heavy, design: .rounded))
                }
                Text(stage.title)
                    .font(.system(size: compact ? 10 : 13, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 1) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: i < stars ? "star.fill" : "star")
                            .font(.system(size: compact ? 9 : 12, weight: .bold))
                            .foregroundStyle(i < stars ? Color(uiColor: StarFlagNode.gold) : .black.opacity(0.35))
                    }
                }
            }
            .foregroundStyle(.black.opacity(open ? 0.8 : 0.4))
            .frame(width: compact ? 72 : 96)
            .padding(.vertical, compact ? 5 : 8)
            .background(chosen ? Color(uiColor: StarFlagNode.gold) : .white.opacity(open ? 0.85 : 0.5),
                        in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(.black.opacity(chosen ? 0.5 : 0.15), lineWidth: chosen ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
        .disabled(!open)
        .accessibilityLabel("Stage \(stage.number), \(stage.title), \(open ? "\(stars) stars" : "locked")")
    }
}

/// While flying a windy stage: which way the wind blows, at the top.
struct WindBadge: View {
    let windX: Double
    @Environment(\.compactLayout) private var compact

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "wind")
            Text(windX > 0 ? "Tailwind" : "Headwind")
            Image(systemName: windX > 0 ? "arrow.right" : "arrow.left")
        }
        .font(.system(size: compact ? 14 : 18, weight: .bold, design: .rounded))
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(.black.opacity(0.4), in: Capsule())
    }
}
