import SwiftUI
import FlightCore

/// His plane's name on the planning screen; a tap opens the parts picker.
struct PlaneChip: View {
    let model: GameModel
    @Environment(\.compactLayout) private var compact

    var body: some View {
        Button {
            model.showingPlayers = false
            model.showingBuilder = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "wrench.and.screwdriver.fill")
                Text(model.plane.name)
            }
            .font(.system(size: compact ? 17 : 21, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(model.plane.bodyPaint.colour.opacity(0.9), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.8), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.2), radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(model.plane.name). Change the plane")
    }
}

/// The parts picker (M5): one part from each row, two paints and a name.
/// Every part is a real one with its own size, weight and place, so swapping
/// one changes how the plane flies, and the ballast track behind this panel
/// changes colour to show it.
struct BuilderPanel: View {
    @Bindable var model: GameModel
    @Environment(\.compactLayout) private var compact
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var name = ""
    @FocusState private var naming: Bool

    var body: some View {
        VStack(spacing: compact ? 8 : 12) {
            HStack(spacing: 10) {
                TextField("Name", text: $name)
                    .focused($naming)
                    .submitLabel(.done)
                    .onSubmit(commitName)
                    .font(.system(size: compact ? 20 : 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 10))
                    .onChange(of: name) { _, new in
                        if new.count > Plane.maxNameLength { name = String(new.prefix(Plane.maxNameLength)) }
                    }
                    .accessibilityLabel("Plane name")
                Button {
                    commitName()
                    model.showingBuilder = false
                } label: {
                    Text("Done")
                        .font(.system(size: compact ? 18 : 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(Color.orange, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            if verticalSizeClass != .compact {
                PlanePicture(plane: model.plane)
                    .frame(height: compact ? 64 : 96)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                    if verticalSizeClass == .compact {
                        PlanePicture(plane: model.plane)
                            .frame(height: 56)
                    }
                    row("Wings", PlaneBuild.Wing.allCases, model.plane.build.wing,
                        name: Self.name, hint: Self.hint) { model.plane.build.wing = $0 }
                    row("Tail", PlaneBuild.Tail.allCases, model.plane.build.tail,
                        name: Self.name, hint: Self.hint) { model.plane.build.tail = $0 }
                    row("Body", PlaneBuild.Body.allCases, model.plane.build.body,
                        name: Self.name, hint: Self.hint) { model.plane.build.body = $0 }
                    row("Nose", PlaneBuild.Nose.allCases, model.plane.build.nose,
                        name: Self.name, hint: Self.hint) { model.plane.build.nose = $0 }
                    paints("Body paint", model.plane.bodyPaint) { model.plane.bodyPaint = $0 }
                    paints("Wing paint", model.plane.wingPaint) { model.plane.wingPaint = $0 }
                }
                .padding(.horizontal, 2)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(compact ? 12 : 20)
        .frame(maxWidth: compact ? 440 : 520)
        .fixedSize(horizontal: false, vertical: verticalSizeClass != .compact)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: compact ? 20 : 26))
        .onAppear { name = model.plane.name }
        // A name set somewhere else (another player's turn, the demo) shows
        // here too, so closing the panel can't write the old one back.
        .onChange(of: model.plane.name) { _, new in name = new }
        .onDisappear(perform: commitName)
    }

    private func commitName() {
        naming = false
        model.plane.name = Plane.cleanName(name)
        name = model.plane.name
    }

    // MARK: - Rows

    private func row<Option: Hashable>(
        _ title: String, _ options: [Option], _ selected: Option,
        name: @escaping (Option) -> String, hint: @escaping (Option) -> String,
        pick: @escaping (Option) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: compact ? 15 : 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: compact ? 52 : 64, alignment: .leading)
                ForEach(options, id: \.self) { option in
                    let chosen = option == selected
                    Button { pick(option) } label: {
                        Text(name(option))
                            .font(.system(size: compact ? 15 : 18, weight: .bold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, compact ? 7 : 9)
                            .foregroundStyle(chosen ? Color.black : Color.white)
                            .background(chosen ? Color.white : Color.white.opacity(0.18), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            Text(hint(selected))
                .font(.system(size: compact ? 13 : 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(2)
                .padding(.leading, compact ? 60 : 72)
        }
    }

    private func paints(_ title: String, _ selected: Plane.Paint,
                        pick: @escaping (Plane.Paint) -> Void) -> some View {
        HStack(spacing: compact ? 6 : 8) {
            Text(title)
                .font(.system(size: compact ? 15 : 17, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(2)
                .frame(width: compact ? 52 : 64, alignment: .leading)
            ForEach(Plane.Paint.allCases, id: \.self) { paint in
                let chosen = paint == selected
                Button { pick(paint) } label: {
                    Circle().fill(paint.colour)
                        .overlay(Circle().stroke(chosen ? Color.white : Color.black.opacity(0.25),
                                                 lineWidth: chosen ? 3 : 1))
                        .frame(width: compact ? 28 : 34, height: compact ? 28 : 34)
                        .scaleEffect(chosen ? 1.12 : 1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(paint.name)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }

    // MARK: - Words

    static func name(_ wing: PlaneBuild.Wing) -> String { wing.rawValue.capitalized }
    static func name(_ tail: PlaneBuild.Tail) -> String { tail.rawValue.capitalized }
    static func name(_ body: PlaneBuild.Body) -> String { body.rawValue.capitalized }
    static func name(_ nose: PlaneBuild.Nose) -> String { nose.rawValue.capitalized }

    static func hint(_ wing: PlaneBuild.Wing) -> String {
        switch wing {
        case .small: "Light and fast. Comes down quick."
        case .medium: "The all-rounder."
        case .large: "Floats slow and far, but it's heavier."
        }
    }

    static func hint(_ tail: PlaneBuild.Tail) -> String {
        switch tail {
        case .none: "Nothing to keep the nose straight. Watch it tumble."
        case .small: "Light. Keeps it steady if it's balanced right."
        case .large: "Steadier, so the weight can go further back."
        }
    }

    static func hint(_ body: PlaneBuild.Body) -> String {
        switch body {
        case .short: "Lighter, but the tail sits closer in, so it steadies less."
        case .long: "The tail sits further back, so it steadies more."
        }
    }

    static func hint(_ nose: PlaneBuild.Nose) -> String {
        switch nose {
        case .plain: "Just the glider."
        case .weight: "Heavy nose: faster and steeper. Try the lead further back."
        case .propeller: "Pulls for 5 seconds, then you glide. Heavy nose."
        }
    }
}

/// His plane side on, in its paint: the parts drawn to scale from the same
/// numbers the physics uses.
struct PlanePicture: View {
    let plane: Plane

    var body: some View {
        let plane = plane
        return Canvas { ctx, size in
            let airframe = Catalog.airframe(for: plane.build, ballast: Catalog.ballastSweetSpot)
            let body = plane.build.body
            let back = body.tailX - 0.14
            let front = body.noseX + 0.06
            // Room above the axis for the fin, below it for the propeller.
            let unit = min(Double(size.width) / (front - back), Double(size.height) / 0.44)
            let midX = Double(size.width) / 2
            let axisY = Double(size.height) * 0.70
            func p(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: midX + (x - (front + back) / 2) * unit, y: axisY - y * unit)
            }
            PlaneArt.draw(PlaneArt.pieces(panels: airframe.panels, nose: plane.build.nose),
                          in: ctx, unit: unit, point: p,
                          body: plane.bodyPaint.colour, wing: plane.wingPaint.colour)
        }
        .accessibilityLabel("Picture of \(plane.name)")
    }
}

extension Plane.Paint {
    var colour: Color {
        let c = rgb
        return Color(red: c.red, green: c.green, blue: c.blue)
    }
}
