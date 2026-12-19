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
            let back = body.tailX - 0.12
            let front = body.noseX + 0.06
            let unit = min(Double(size.width) / (front - back), Double(size.height) / 0.34)
            let midX = Double(size.width) / 2
            let axisY = Double(size.height) * 0.55
            func p(_ x: Double, _ y: Double) -> CGPoint {
                CGPoint(x: midX + (x - (front + back) / 2) * unit, y: axisY - y * unit)
            }
            let outline = Color(white: 0.18)
            let bodyColour = plane.bodyPaint.colour
            let wingColour = plane.wingPaint.colour

            // Fin and stabiliser.
            if let tail = airframe.panels.first(where: { $0.role == .tail }) {
                let lead = tail.x + 0.02, trail = tail.x - 0.125 * (tail.chord / 0.12)
                var fin = Path()
                fin.move(to: p(lead, 0.01))
                fin.addLine(to: p(tail.x - 0.07, 0.16))
                fin.addLine(to: p(trail, 0.16))
                fin.addLine(to: p(trail, 0.01))
                fin.closeSubpath()
                ctx.fill(fin, with: .color(bodyColour))
                ctx.stroke(fin, with: .color(outline), lineWidth: 1)
                // From the leading edge, a quarter chord ahead of the
                // panel's point, back over the whole chord.
                let stab = Path(roundedRect: CGRect(x: p(tail.x - 0.75 * tail.chord, 0).x, y: p(0, 0.012).y,
                                                    width: tail.chord * unit, height: 0.018 * unit),
                                cornerRadius: 0.008 * unit)
                ctx.fill(stab, with: .color(wingColour))
                ctx.stroke(stab, with: .color(outline), lineWidth: 1)
            }

            // Fuselage.
            let nose = body.noseX
            let tailEnd = body.tailX - 0.1
            var hull = Path()
            hull.move(to: p(nose, -0.004))
            hull.addQuadCurve(to: p(nose - 0.12, 0.048), control: p(nose - 0.005, 0.044))
            hull.addLine(to: p(nose - 0.36, 0.040))
            hull.addLine(to: p(nose - 0.55, 0.016))
            hull.addLine(to: p(tailEnd, 0.013))
            hull.addLine(to: p(tailEnd, -0.010))
            hull.addLine(to: p(nose - 0.55, -0.013))
            hull.addLine(to: p(nose - 0.36, -0.034))
            hull.addLine(to: p(nose - 0.12, -0.042))
            hull.addQuadCurve(to: p(nose, -0.004), control: p(nose - 0.01, -0.040))
            hull.closeSubpath()
            ctx.fill(hull, with: .color(bodyColour))
            ctx.stroke(hull, with: .color(outline), lineWidth: 1)
            let canopyCentre = p(nose - 0.15, 0.040)
            let canopy = Path(ellipseIn: CGRect(x: canopyCentre.x - 0.075 * unit, y: canopyCentre.y - 0.0225 * unit,
                                                width: 0.15 * unit, height: 0.045 * unit))
            ctx.fill(canopy, with: .color(Color(red: 0.10, green: 0.16, blue: 0.28)))

            // Wing, seen edge on: a thin section, thicker for a bigger wing,
            // from its leading edge (a quarter chord ahead of the panel's
            // point) back over the chord, as the flight scene draws it.
            if let wing = airframe.panels.first(where: { $0.role == .wing }) {
                let c = wing.chord
                let section = Path(roundedRect: CGRect(x: p(wing.x - 0.75 * c, 0).x, y: p(0, 0.03).y,
                                                       width: c * unit, height: 0.12 * c * unit),
                                   cornerRadius: 0.06 * c * unit)
                ctx.fill(section, with: .color(wingColour))
                ctx.stroke(section, with: .color(outline), lineWidth: 1)
            }

            // Nose fitting.
            switch plane.build.nose {
            case .plain:
                break
            case .weight:
                let centre = p(nose, 0)
                let cone = Path(ellipseIn: CGRect(x: centre.x - 0.045 * unit, y: centre.y - 0.03 * unit,
                                                  width: 0.08 * unit, height: 0.06 * unit))
                ctx.fill(cone, with: .color(Color(white: 0.3)))
                ctx.stroke(cone, with: .color(outline), lineWidth: 1)
            case .propeller:
                let hub = p(nose + 0.015, 0)
                ctx.fill(Path(ellipseIn: CGRect(x: hub.x - 0.025 * unit, y: hub.y - 0.018 * unit,
                                                width: 0.05 * unit, height: 0.036 * unit)),
                         with: .color(Color(white: 0.85)))
                ctx.fill(Path(roundedRect: CGRect(x: hub.x + 0.015 * unit, y: hub.y - 0.11 * unit,
                                                  width: 0.014 * unit, height: 0.22 * unit),
                              cornerRadius: 0.006 * unit),
                         with: .color(Color(white: 0.22)))
            }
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
