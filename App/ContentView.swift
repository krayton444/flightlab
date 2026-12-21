import SwiftUI
import SpriteKit
import FlightCore

struct ContentView: View {
    /// ContentView's safe area, which overlays report their frames in.
    static let safeAreaSpace = "FlightLabSafeArea"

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
                overlay(width: geo.size.width)
                    .animation(.easeOut(duration: 0.2), value: model.phase)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .coordinateSpace(.named(Self.safeAreaSpace))
            .environment(\.compactLayout, isCompact)
            .environment(\.safeAreaOrigin, CGPoint(x: geo.safeAreaInsets.leading, y: geo.safeAreaInsets.top))
            // The SpriteKit scene draws edge to edge, so it is told where the
            // safe area is and lays its meters out inside it.
            .onChange(of: geo.safeAreaInsets, initial: true) { _, insets in
                model.scene.safeInsets = UIEdgeInsets(
                    top: insets.top, left: insets.leading, bottom: insets.bottom, right: insets.trailing)
            }
        }
    }

    /// Narrower in a narrow window, such as one side of Split View, so it
    /// never runs off the edge.
    private func hangar(width: CGFloat) -> some View {
        HangarPanel(model: model)
            .frame(width: min(isCompact ? 300 : 360, max(240, width - 32)))
    }

    /// What the stars are for this throw. A tap picks the mission: the
    /// bomb run's stages, the main game, or free play: the flags for
    /// distance, or the landing strip.
    private var flagsHint: some View {
        Menu {
            Section("Bomb run") { missionButton(.drop) }
            Section("Free play") {
                missionButton(.distance)
                missionButton(.strip)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "star.fill")
                Text(model.mission == .drop ? "Bomb run: stage \(model.bombStage)" : model.mission.hint)
                Image(systemName: "chevron.down")
                    .font(.system(size: isCompact ? 13 : 15, weight: .heavy))
            }
            .font(.system(size: isCompact ? 17 : 21, weight: .bold, design: .rounded))
            .foregroundStyle(.black.opacity(0.8))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Color(uiColor: StarFlagNode.gold).opacity(0.9), in: Capsule())
        }
        .accessibilityLabel("Mission: \(model.mission.title)")
    }

    private func missionButton(_ mission: Mission) -> some View {
        Button {
            model.mission = mission
        } label: {
            if mission == model.mission {
                Label(mission.title, systemImage: "checkmark")
            } else {
                Text(mission.title)
            }
        }
    }

    /// A phone on its side: the Drop controls go in the bottom-left corner.
    private var dropOnLeft: Bool { verticalSizeClass == .compact }

    /// On a bomb run, the button that lets the bomb go.
    @ViewBuilder
    private var dropButton: some View {
        if model.mission == .drop && !model.bombDropped && !model.flewIntoTarget {
            // Upright and on an iPad they sit in the middle of the bottom
            // edge, and the aiming view keeps the grass above them. On a
            // phone on its side the screen is too short for that, so they go
            // in the bottom-left corner, behind the plane: the target is
            // always ahead of it.
            VStack(alignment: dropOnLeft ? .leading : .center) {
                Spacer()
                VStack(spacing: 8) {
                    // On a windy stage, which way it blows, just above the
                    // button: clear of the meters and the readout.
                    if model.nextWind != 0 {
                        WindBadge(windX: model.nextWind)
                            .allowsHitTesting(false)
                    }
                    BigButton(title: "Drop", systemImage: "flame.fill", colour: .red) {
                        model.dropBomb()
                    }
                }
                .reportFrame { model.scene.dropControlsFrame = $0 }
                .padding(.bottom, isCompact ? 20 : 40)
                .padding(.leading, dropOnLeft ? 20 : 0)
            }
            .frame(maxWidth: .infinity, alignment: dropOnLeft ? .leading : .center)
            .transition(.opacity)
        }
    }

    private var throwButton: some View {
        BigButton(title: "Throw it", systemImage: "paperplane.fill") {
            model.launch()
        }
    }

    @ViewBuilder
    private func overlay(width: CGFloat) -> some View {
        switch model.phase {
        case .ready:
            // Planning: the whole course with its star flags, the hangar,
            // and Throw.
            VStack {
                // Who's throwing and their plane, with what the flags are
                // for beside them where there's room.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { PlayersChip(model: model); PlaneChip(model: model); flagsHint }
                    VStack(spacing: 8) {
                        HStack(spacing: 10) { PlayersChip(model: model); PlaneChip(model: model) }
                        flagsHint
                    }
                    VStack(spacing: 8) { PlayersChip(model: model); PlaneChip(model: model) }
                }
                .padding(.horizontal, 16)
                .padding(.top, isCompact ? 10 : 24)
                if model.mission == .drop {
                    BombStageBar(model: model)
                        .padding(.horizontal, 16)
                        .padding(.top, isCompact ? 6 : 10)
                        .reportFrame { model.scene.stageBarFrame = $0 }
                        .onDisappear { model.scene.stageBarFrame = nil }
                }
                Spacer()
                // The hangar beside Throw where there's room, above it on a
                // phone held upright.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .bottom, spacing: 20) { hangar(width: width); throwButton }
                    VStack(spacing: 12) { hangar(width: width); throwButton }
                }
                .padding(.horizontal, 16)
                .reportFrame { model.scene.planningPanelFrame = $0 }
                .padding(.bottom, isCompact ? 16 : 40)
            }
            // Full width, so the dimming behind the players and parts panels
            // reaches both edges rather than stopping at the hangar's width.
            .frame(maxWidth: .infinity)
            .overlay {
                if model.showingPlayers {
                    ZStack {
                        // Dims the course and keeps a stray tap off it.
                        Color.black.opacity(0.35)
                            .ignoresSafeArea()
                            .onTapGesture { model.showingPlayers = false }
                        PlayersPanel(model: model)
                            .padding(16)
                    }
                    .transition(.opacity)
                }
                if model.showingBuilder {
                    ZStack {
                        Color.black.opacity(0.35)
                            .ignoresSafeArea()
                            .onTapGesture { model.showingBuilder = false }
                        BuilderPanel(model: model)
                            .padding(isCompact ? 8 : 16)
                    }
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.2), value: model.showingPlayers)
            .animation(.easeOut(duration: 0.2), value: model.showingBuilder)
        case .flying:
            dropButton
        case .ended(let outcome):
            EndCard(model: model, outcome: outcome)
                .transition(.scale(scale: 0.9).combined(with: .opacity))
        case .replay:
            ReplayControls(model: model)
        }
    }
}

/// The hangar (M4): where the lead weight sits, his plane balanced on it,
/// and how steady that makes it. No numbers: the seesaw shows the balance
/// point moving, the meter shows how much stability is left, and the track
/// is coloured by what a hands-off throw of these parts really does.
struct HangarPanel: View {
    @Bindable var model: GameModel
    @Environment(\.compactLayout) private var compact

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            BalanceView(build: model.plane.build, ballast: model.ballast)
                // Tall enough for the canopy and the half-height fin with the
                // plane its full width (0.16 m above the axis).
                .frame(height: compact ? 62 : 70)
            // While a new build is being measured, the track is plain and the
            // chip says so, rather than showing the last build's reading.
            BallastTrack(value: $model.ballast, bands: model.checkingBands ? [] : model.bands)
                .frame(height: 30)
            HStack(spacing: 10) {
                StabilityMeter(fraction: model.stabilityFraction, stability: model.stability)
                    .frame(height: 12)
                // White on a solid chip of the meter's colour: green text on
                // the grey glass was hard to read.
                Text(model.checkingBands ? "Checking" : Self.word(for: model.stability))
                    .font(.system(size: compact ? 14 : 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(model.checkingBands ? Color.gray : Self.chipColour(for: model.stability),
                                in: Capsule())
                    .frame(width: compact ? 84 : 94, alignment: .trailing)
            }
        }
        .padding(compact ? 10 : 14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }

    static func word(for stability: Ballast.Stability) -> String {
        switch stability {
        case .steady: "Steady"
        case .twitchy: "Wobbly"
        case .dives: "Dives"
        case .tumbles: "Tumbles"
        }
    }

    /// Darker than the meter, so white text on it reads.
    static func chipColour(for stability: Ballast.Stability) -> Color {
        switch stability {
        case .steady: Color(red: 0.10, green: 0.52, blue: 0.22)
        case .twitchy: Color(red: 0.80, green: 0.42, blue: 0.0)
        case .dives: Color(red: 0.42, green: 0.22, blue: 0.68)
        case .tumbles: Color(red: 0.78, green: 0.13, blue: 0.10)
        }
    }

    static func colour(for stability: Ballast.Stability) -> Color {
        switch stability {
        case .steady: .green
        case .twitchy: .orange
        case .dives: Color(red: 0.62, green: 0.40, blue: 0.92)
        case .tumbles: .red
        }
    }
}

/// His plane side on, nose right, balanced on a triangle under its centre
/// of gravity, with the lead block where the slider puts it and a blue
/// diamond at the neutral point. The gap between triangle and diamond is
/// the margin, and it moves when a part changes.
struct BalanceView: View {
    let build: PlaneBuild
    let ballast: Double

    /// Body x shown, tail to nose.
    static let minX = -0.86, maxX = 0.38

    var body: some View {
        // Canvas draws off the main actor, so it gets plain copies.
        let minX = Self.minX, maxX = Self.maxX
        let build = build, ballast = ballast
        return Canvas { context, size in
            let w = Double(size.width), h = Double(size.height)
            // Metres the drawing reaches above and below the axis, with a
            // little slack: the large tail's half-height fin on top (0.144),
            // the propeller's lower blade underneath (0.110).
            let above = 0.15, below = 0.115
            // The height is shared in that proportion, so neither end is
            // cut off.
            let axisY = h * above / (above + below)
            // Points per metre: the plane's length across the strip, unless
            // the strip is too short for it, then less. Centred either way.
            let unit = min(w / (maxX - minX), h / (above + below))
            func x(_ body: Double) -> Double { w / 2 + (body - 0.5 * (minX + maxX)) * unit }
            let airframe = Catalog.airframe(for: build, ballast: ballast)
            let ink = Color.white

            // The plane itself, in the bare white art: the marks on it are
            // what this picture is for. The strip is short, so the fin is
            // drawn at half height; it has no part in the balance.
            PlaneArt.draw(PlaneArt.pieces(panels: airframe.panels, nose: build.nose, finScale: 0.5),
                          in: context, unit: unit, point: { CGPoint(x: x($0), y: axisY - $1 * unit) },
                          body: nil, wing: nil)

            // The lead block.
            let lead = Ballast.weightX(forCentreOfGravity: ballast)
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
            let cg = x(airframe.centreOfGravityX)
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
        .accessibilityLabel("Plane balanced on its centre of gravity")
    }
}

/// The ballast slider: drag right to move the lead toward the nose. The
/// track is coloured by what a hands-off throw does with the weight there:
/// orange where it porpoises, red where it tumbles, purple where it dives
/// into the ground. None of it is blocked, because finding the cliff is the
/// lesson.
struct BallastTrack: View {
    @Binding var value: Double
    let bands: [Ballast.Stability]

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
            let runs = Self.runs(bands)
            let step = usable / Double(max(bands.count - 1, 1))
            ZStack(alignment: .topLeading) {
                Capsule().fill(Color.white.opacity(0.35))
                    .frame(width: geo.size.width, height: 8)
                    .offset(y: mid - 4)
                // Each run of samples covers from half a step before its
                // first to half a step after its last; the ends reach the
                // track's ends.
                ForEach(runs.indices, id: \.self) { i in
                    let run = runs[i]
                    let start = run.first == 0 ? 0 : inset + (Double(run.first) - 0.5) * step
                    let end = run.last == bands.count - 1
                        ? Double(geo.size.width) : inset + (Double(run.last) + 0.5) * step
                    if run.stability != .steady {
                        Rectangle().fill(HangarPanel.colour(for: run.stability).opacity(0.8))
                            .frame(width: max(end - start, 1), height: 8)
                            .clipShape(Capsule())
                            .offset(x: start, y: mid - 4)
                    }
                }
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
        .accessibilityValue(HangarPanel.word(for: HandsOff.reading(bands, at: value)))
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

extension BallastTrack {
    struct Run {
        let stability: Ballast.Stability
        let first: Int
        let last: Int
    }

    /// Neighbouring samples that read the same, joined up.
    static func runs(_ bands: [Ballast.Stability]) -> [Run] {
        var runs: [Run] = []
        for (i, band) in bands.enumerated() {
            if let last = runs.last, last.stability == band {
                runs[runs.count - 1] = Run(stability: band, first: last.first, last: i)
            } else {
                runs.append(Run(stability: band, first: i, last: i))
            }
        }
        return runs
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
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// A phone on its side has no height to spare once the players' scores
    /// are on the card, so the little flight picture goes.
    private var showsPicture: Bool {
        !(model.match.isMultiplayer && verticalSizeClass == .compact)
    }

    var body: some View {
        VStack(spacing: compact ? 12 : 20) {
            if model.match.isMultiplayer {
                RoundWinner(model: model)
            }
            Text(model.plane.name)
                .font(.system(size: compact ? 15 : 18, weight: .bold, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(1)
            Text(Self.title(outcome))
                .font(.system(size: compact ? 34 : 44, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
            if model.mission == .distance {
                if showsPicture {
                    FlagsPicture(flown: model.lastFlownPath, distance: model.lastDistance)
                        .frame(maxWidth: compact ? 320 : 440)
                        .frame(height: compact ? 74 : 104)
                }
                FlightNumbers(model: model)
                    .frame(maxWidth: compact ? 320 : 440)
            } else {
                Text(model.missionResult)
                    .font(.system(size: compact ? 20 : 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(uiColor: StarFlagNode.gold))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: compact ? 320 : 440)
                if !model.missionDetail.isEmpty {
                    Text(model.missionDetail)
                        .font(.system(size: compact ? 15 : 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: compact ? 320 : 440)
                }
                if !model.missionNote.isEmpty {
                    Text(model.missionNote)
                        .font(.system(size: compact ? 15 : 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(red: 1.0, green: 0.62, blue: 0.25))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: compact ? 320 : 440)
                }
            }
            StarRow(stars: model.lastStars, size: compact ? 30 : 38)
            if model.match.isMultiplayer {
                Standings(model: model)
                    .frame(maxWidth: compact ? 320 : 440)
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

    private static func title(_ outcome: GameModel.Outcome) -> String {
        switch outcome {
        case .landed: return "Landed"
        case .crashed: return "Crashed"
        case .exploded: return "Boom!"
        }
    }

    @ViewBuilder
    private func buttons(stretch: Bool) -> some View {
        BigButton(title: "Watch replay", systemImage: "play.circle.fill", colour: .blue, stretch: stretch) {
            model.openReplay()
        }
        NextTurnButton(model: model, stretch: stretch)
    }
}

/// How far it flew, his best, and how much farther the next star flag is,
/// in feet.
struct FlightNumbers: View {
    let model: GameModel
    @Environment(\.compactLayout) private var compact

    var body: some View {
        HStack(spacing: compact ? 8 : 12) {
            tile("flew", FeetText.feet(model.lastDistance))
            if let best = model.shownBest {
                tile("best", FeetText.feet(best), highlight: model.lastWasBest)
            }
            if let next = StarFlags.nextFlag(after: model.lastDistance) {
                tile("to next star", FeetText.feet(next - model.lastDistance),
                     colour: Color(uiColor: StarFlagNode.gold))
            }
        }
    }

    private func tile(_ caption: String, _ value: String, highlight: Bool = false,
                      colour: Color = .white) -> some View {
        VStack(spacing: 2) {
            Text(caption)
                .font(.system(size: compact ? 13 : 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
            Text(value)
                .font(.system(size: compact ? 20 : 26, weight: .heavy, design: .rounded))
                .foregroundStyle(highlight ? Color.yellow : colour)
                .shadow(color: highlight ? .orange.opacity(0.8) : .clear, radius: 5)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 6 : 8)
        .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// The whole flight at a glance: the flown path in white down to where it
/// touched, and the three star flags standing on the ground, gold for the
/// ones it got past. Heights are stretched three times over distances so a
/// long glide from a 30 m cliff isn't a flat line.
struct FlagsPicture: View {
    let flown: [PathPoint]
    let distance: Double

    var body: some View {
        let flags = StarFlags.metres
        return Canvas { ctx, size in
            let maxX = max(distance, flags.last ?? 0) * 1.08
            let maxY = max(flown.map(\.y).max() ?? 30, 30) * 1.25
            let width = Double(size.width), height = Double(size.height)
            let sx = width / maxX
            let sy = min(sx * 3, height / maxY)
            func pt(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: x * sx, y: height - 4 - y * sy)
            }
            // Ground.
            ctx.fill(Path(CGRect(x: 0, y: size.height - 4, width: size.width, height: 4)),
                     with: .color(Color(red: 0.30, green: 0.52, blue: 0.22)))
            // The flags.
            let gold = Color(uiColor: StarFlagNode.gold)
            for flag in flags {
                let foot = pt(flag, 0)
                let reached = distance >= flag
                let flagHeight = min(30, Double(size.height) - 8)
                ctx.fill(Path(CGRect(x: foot.x - 1.5, y: foot.y - flagHeight, width: 3, height: flagHeight)),
                         with: .color(.white.opacity(reached ? 1 : 0.6)))
                var pennant = Path()
                pennant.move(to: CGPoint(x: foot.x + 1.5, y: foot.y - flagHeight))
                pennant.addLine(to: CGPoint(x: foot.x + 17, y: foot.y - flagHeight + 6))
                pennant.addLine(to: CGPoint(x: foot.x + 1.5, y: foot.y - flagHeight + 12))
                pennant.closeSubpath()
                ctx.fill(pennant, with: .color(reached ? gold : .white.opacity(0.45)))
            }
            // The flight.
            let path = Path { p in p.addLines(PathMath.forwardEnvelope(flown).map { pt($0.x, $0.y) }) }
            ctx.stroke(path, with: .color(.white),
                       style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            let touch = pt(distance, 0)
            ctx.fill(Path(ellipseIn: CGRect(x: touch.x - 5, y: touch.y - 5, width: 10, height: 10)),
                     with: .color(.white))
        }
        .padding(8)
        .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Three stars, one for each flag the flight got past. They pop in one at a time; the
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
    /// Calls `action` with this view's frame in the SpriteKit view's
    /// coordinate space (points, origin at the top left of the window, safe
    /// area included), so the scene can keep its meters out from under the
    /// overlay. Measured from ContentView's safe area and moved by its
    /// insets, rather than taken in global coordinates, so it is still right
    /// when the game's window doesn't start at the top left of the screen.
    func reportFrame(_ action: @escaping (CGRect) -> Void) -> some View {
        modifier(FrameReporter(action: action))
    }
}

private struct FrameReporter: ViewModifier {
    let action: (CGRect) -> Void
    @Environment(\.safeAreaOrigin) private var origin

    func body(content: Content) -> some View {
        content.background {
            GeometryReader { geo in
                let frame = geo.frame(in: .named(ContentView.safeAreaSpace))
                    .offsetBy(dx: origin.x, dy: origin.y)
                Color.clear.onChange(of: frame, initial: true) { _, frame in
                    action(frame)
                }
            }
        }
    }
}

private struct SafeAreaOriginKey: EnvironmentKey {
    static let defaultValue: CGPoint = .zero
}

extension EnvironmentValues {
    /// Where ContentView's safe area starts in the window: its top and
    /// leading insets.
    var safeAreaOrigin: CGPoint {
        get { self[SafeAreaOriginKey.self] }
        set { self[SafeAreaOriginKey.self] = newValue }
    }
}

// MARK: - Players

/// On the planning screen: how many are playing and whose turn it is. Tap
/// to change players or colours.
struct PlayersChip: View {
    let model: GameModel
    @Environment(\.compactLayout) private var compact

    var body: some View {
        Button {
            model.showingBuilder = false
            model.showingPlayers = true
        } label: {
            HStack(spacing: 8) {
                if model.match.isMultiplayer {
                    let player = model.match.currentPlayer
                    Circle().fill(player.colour.colour)
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                        .frame(width: 20, height: 20)
                    Text("\(player.colour.name)'s turn")
                } else {
                    Image(systemName: "person.fill")
                    Text("1 player")
                }
            }
            .font(.system(size: compact ? 17 : 21, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.6), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.match.isMultiplayer
            ? "\(model.match.currentPlayer.colour.name)'s turn. Change players"
            : "One player. Change players")
    }
}

/// How many are playing, one to four, and each player's colour. Passing the
/// device round, each player races the others' best flights.
struct PlayersPanel: View {
    let model: GameModel
    @Environment(\.compactLayout) private var compact

    var body: some View {
        VStack(spacing: compact ? 12 : 18) {
            Text("Players")
                .font(.system(size: compact ? 24 : 30, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            HStack(spacing: 10) {
                ForEach(1 ... Match.maxPlayers, id: \.self) { count in
                    let chosen = model.match.players.count == count
                    Button {
                        model.setPlayerCount(count)
                    } label: {
                        Text("\(count)")
                            .font(.system(size: compact ? 24 : 30, weight: .heavy, design: .rounded))
                            .frame(width: compact ? 52 : 64, height: compact ? 52 : 64)
                            .foregroundStyle(chosen ? Color.black : Color.white)
                            .background(chosen ? Color.white : Color.white.opacity(0.2), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(count == 1 ? "1 player" : "\(count) players")
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            if model.match.isMultiplayer {
                HStack(alignment: .top, spacing: compact ? 10 : 16) {
                    ForEach(model.match.players.indices, id: \.self) { i in
                        colourPicker(i)
                    }
                }
                Text("Tap a colour to change it")
                    .font(.system(size: compact ? 13 : 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
            } else {
                Text("Race your best flight")
                    .font(.system(size: compact ? 15 : 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
            }
            HStack(spacing: 12) {
                if model.match.isMultiplayer && model.match.players.contains(where: { $0.flights > 0 }) {
                    BigButton(title: "Start over", systemImage: "arrow.uturn.backward", colour: .gray) {
                        model.startOver()
                    }
                }
                BigButton(title: "Done", systemImage: "checkmark") {
                    model.showingPlayers = false
                }
            }
        }
        .padding(compact ? 18 : 28)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }

    private func colourPicker(_ i: Int) -> some View {
        let player = model.match.players[i]
        return Button {
            model.cycleColour(of: i)
        } label: {
            VStack(spacing: 4) {
                Circle().fill(player.colour.colour)
                    .overlay(Circle().stroke(.white, lineWidth: 3))
                    .frame(width: compact ? 44 : 56, height: compact ? 44 : 56)
                Text(player.colour.name)
                    .font(.system(size: compact ? 14 : 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
            }
            .frame(minWidth: compact ? 56 : 68)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Player \(i + 1), \(player.colour.name). Change colour")
    }
}

/// Fly again, or with others, hand over to whoever's next.
struct NextTurnButton: View {
    let model: GameModel
    var stretch = false

    var body: some View {
        if model.match.isMultiplayer {
            let next = model.match.nextPlayer
            BigButton(title: "\(next.colour.name)'s turn", systemImage: "arrow.right.circle.fill",
                      colour: next.colour.colour, stretch: stretch) {
                model.plan()
            }
        } else {
            BigButton(title: "Fly again", systemImage: "arrow.counterclockwise", stretch: stretch) {
                model.plan()
            }
        }
    }
}

/// Once everyone has had a turn: who's farthest, with a trophy.
struct RoundWinner: View {
    let model: GameModel
    @Environment(\.compactLayout) private var compact

    var body: some View {
        let winners = model.roundWinners
        if !winners.isEmpty {
            let names = winners.map { model.match.players[$0].colour.name }
            let colour = model.match.players[winners[0]].colour.colour
            HStack(spacing: 10) {
                Image(systemName: "trophy.fill")
                    .foregroundStyle(.yellow)
                    .shadow(color: .orange.opacity(0.8), radius: 5)
                Text(winners.count == 1
                     ? "\(names[0]) wins round \(model.finishedRound)!"
                     : "\(names.formatted(.list(type: .and))) tie round \(model.finishedRound)!")
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .font(.system(size: compact ? 22 : 28, weight: .heavy, design: .rounded))
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(colour, in: Capsule())
            .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
        }
    }
}

/// Every player's best so far, in turn order, with a crown on the leader and
/// a ring round whoever just flew.
struct Standings: View {
    let model: GameModel
    @Environment(\.compactLayout) private var compact

    private static func spoken(_ player: Player, leading: Bool) -> String {
        let best = player.best.map { FeetText.feet($0.distance) } ?? "none yet"
        return "\(player.colour.name), best \(best)" + (leading ? ", in the lead" : "")
    }

    var body: some View {
        let leaders = model.match.leaders
        HStack(spacing: compact ? 6 : 10) {
            ForEach(model.match.players.indices, id: \.self) { i in
                let player = model.match.players[i]
                VStack(spacing: 2) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: compact ? 13 : 16, weight: .bold))
                        .foregroundStyle(.yellow)
                        .opacity(leaders.contains(i) ? 1 : 0)
                    HStack(spacing: 5) {
                        Circle().fill(player.colour.colour)
                            .overlay(Circle().stroke(.white, lineWidth: 1.5))
                            .frame(width: compact ? 12 : 14, height: compact ? 12 : 14)
                        Text(player.best.map { FeetText.feet($0.distance) } ?? "–")
                            .font(.system(size: compact ? 15 : 19, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, compact ? 5 : 7)
                    .frame(maxWidth: .infinity)
                    .background(player.colour.colour.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(.white, lineWidth: i == model.match.current ? 2 : 0))
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Self.spoken(player, leading: leaders.contains(i)))
            }
        }
    }
}
