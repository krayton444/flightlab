import CoreGraphics
import FlightCore

/// Where each sprite of the plane goes, worked out from the same panels the
/// physics flies, so the picture and the model agree about where every
/// surface is and how big it is. Shared by the flight scene (SpriteKit) and
/// the hangar pictures (SwiftUI), so they all draw the same plane.
///
/// Everything here is in body frame, metres from the airframe origin
/// (+x forward, +y up). The art itself is white and pale grey so it can be
/// multiplied by the player's paint.
enum PlaneArt {
    enum Paint: Sendable { case body, wing, none }

    enum Role: Equatable, Sendable {
        case body, wing, fin, canopy, noseWeight, propeller
        case stabiliser(id: String)
    }

    struct Piece: Sendable {
        var image: String
        var role: Role
        /// The anchor point's place on the airframe.
        var position: CGPoint
        /// Drawn size of the whole image, margins included.
        var size: CGSize
        /// Anchor within the image, 0...1, origin bottom-left (SpriteKit's
        /// convention). Rotation turns about it.
        var anchor: CGPoint
        /// Radians, nose-up positive. For a lifting surface this already
        /// takes out the slight tilt the artist drew the section with, so
        /// the drawn chord line is the model's chord line.
        var rotation: Double
        var paint: Paint
        var z: CGFloat
    }

    /// The fuselage sprite for a body panel.
    static func hullSprite(for body: Panel) -> String {
        body.chord > 0.85 ? "fuselage-long" : "fuselage-short"
    }

    /// Fuselage depth, metres, as the artist drew that hull. The art is
    /// drawn to the body panel's length; it is stretched lengthways a little
    /// further, to reach back to the tail's mounting point.
    static func bodyHeight(panels: [Panel]) -> Double {
        let body = panels.first { $0.role == .body }
        let s = sprite(body.map(hullSprite) ?? "fuselage-long")
        return s.opaque.height * s.metresPerPixel
    }

    static let canopyWidth = 0.16
    static let propellerHeight = 0.22
    static let noseWeightDiameter = 0.065

    static func sprite(_ name: String) -> PlaneArtGeometry.Sprite {
        PlaneArtGeometry.sprites[name]!
    }

    /// Fuselage reach: nose tip and the end of the boom.
    static func bodySpan(panels: [Panel]) -> (front: Double, back: Double)? {
        guard let body = panels.first(where: { $0.role == .body }) else { return nil }
        let front = body.x + 0.5 * body.chord
        let tail = panels.first { $0.role == .tail }
        let back = min(tail.map { $0.x - 0.75 * $0.chord } ?? .infinity, body.x - 0.5 * body.chord)
        return (front, back)
    }

    /// `finScale` shrinks the fin alone, for a picture too short for it.
    static func pieces(panels: [Panel], nose: PlaneBuild.Nose, finScale: Double = 1) -> [Piece] {
        var pieces: [Piece] = []
        if let body = panels.first(where: { $0.role == .body }), let span = bodySpan(panels: panels) {
            let name = hullSprite(for: body)
            let s = sprite(name)
            let bodyHeight = s.opaque.height * s.metresPerPixel
            let mx = (span.front - span.back) / s.opaque.width
            let my = bodyHeight / s.opaque.height
            pieces.append(Piece(
                image: name, role: .body,
                position: CGPoint(x: span.front, y: 0),
                size: CGSize(width: s.size.width * mx, height: s.size.height * my),
                anchor: CGPoint(x: s.opaque.maxX / s.size.width, y: s.opaque.midY / s.size.height),
                rotation: 0, paint: .body, z: 1))

            // The canopy sits in the top of the hull at its deepest point;
            // drawn behind the hull, so the hull's top line crosses it.
            let c = sprite("canopy-pilot")
            let mc = canopyWidth / c.opaque.width
            pieces.append(Piece(
                image: "canopy-pilot", role: .canopy,
                position: CGPoint(x: span.front - 0.2 * (span.front - span.back),
                                  y: 0.5 * bodyHeight - 0.014),
                size: CGSize(width: c.size.width * mc, height: c.size.height * mc),
                anchor: CGPoint(x: c.opaque.midX / c.size.width, y: c.opaque.minY / c.size.height),
                rotation: 0, paint: .none, z: 0.5))

            switch nose {
            case .plain:
                break
            case .weight:
                let w = sprite("nose-weight")
                let m = noseWeightDiameter / w.opaque.height
                pieces.append(Piece(
                    image: "nose-weight", role: .noseWeight,
                    position: CGPoint(x: span.front + 0.005, y: 0),
                    size: CGSize(width: w.size.width * m, height: w.size.height * m),
                    anchor: CGPoint(x: w.opaque.midX / w.size.width, y: w.opaque.midY / w.size.height),
                    rotation: 0, paint: .none, z: 1.5))
            case .propeller:
                pieces.append(propeller(spinning: false, front: span.front))
            }
        }

        for panel in panels where panel.role == .wing || panel.isControlSurface {
            let isWing = panel.role == .wing
            let name: String
            if isWing {
                name = panel.chord < 0.21 ? "wing-small" : (panel.chord < 0.27 ? "wing-medium" : "wing-large")
            } else {
                name = panel.chord < 0.13 ? "tail-small-stab" : "tail-large-stab"
            }
            let s = sprite(name)
            let le = s.leadingEdge, te = s.trailingEdge
            let chordPixels = hypot(le.x - te.x, le.y - te.y)
            let m = panel.chord / chordPixels
            let drawnTilt = atan2(le.y - te.y, le.x - te.x)
            // Aerodynamic centre: a quarter chord back from the leading edge.
            let qc = CGPoint(x: le.x + 0.25 * (te.x - le.x), y: le.y + 0.25 * (te.y - le.y))
            let rotation = panel.incidence - drawnTilt
            pieces.append(Piece(
                image: name, role: isWing ? .wing : .stabiliser(id: panel.id),
                position: CGPoint(x: panel.x, y: panel.y),
                size: CGSize(width: s.size.width * m, height: s.size.height * m),
                anchor: CGPoint(x: qc.x / s.size.width, y: qc.y / s.size.height),
                rotation: rotation, paint: .wing, z: isWing ? 3 : 2.2))

            // The fin stands over the stabiliser's trailing edge, at the
            // size the artist drew it.
            if panel.role == .tail {
                let finName = name.replacingOccurrences(of: "-stab", with: "-fin")
                let f = sprite(finName)
                let teOffset = CGPoint(x: (te.x - qc.x) * m, y: (te.y - qc.y) * m)
                let c = cos(rotation), sn = sin(rotation)
                let teBody = CGPoint(x: panel.x + teOffset.x * c - teOffset.y * sn,
                                     y: panel.y + teOffset.x * sn + teOffset.y * c)
                let mf = f.metresPerPixel * finScale
                pieces.append(Piece(
                    image: finName, role: .fin,
                    position: CGPoint(x: teBody.x, y: teBody.y + (f.root.y - f.trailingEdge.y) * mf),
                    size: CGSize(width: f.size.width * mf, height: f.size.height * mf),
                    anchor: CGPoint(x: f.root.x / f.size.width, y: f.root.y / f.size.height),
                    rotation: 0, paint: .body, z: 2))
            }
        }
        return pieces.sorted { $0.z < $1.z }
    }

    /// The propeller, still or as the spinning blur, hub just ahead of the nose.
    static func propeller(spinning: Bool, front: Double) -> Piece {
        let name = spinning ? "propeller-spin" : "propeller"
        let p = sprite(name)
        let m = propellerHeight / p.opaque.height
        return Piece(
            image: name, role: .propeller,
            position: CGPoint(x: front + 0.02, y: 0),
            size: CGSize(width: p.size.width * m, height: p.size.height * m),
            anchor: CGPoint(x: p.opaque.midX / p.size.width, y: p.opaque.midY / p.size.height),
            rotation: 0, paint: .none, z: 2.5)
    }

    /// A crash sprite's length as the artist drew it, metres.
    static func crashLength(_ name: String) -> Double {
        let s = sprite(name)
        return s.opaque.width * s.metresPerPixel
    }

    /// One crash sprite, `length` metres along its opaque part, anchored at
    /// its middle. Uniformly scaled, unless `stretch` lengthens it alone, as
    /// the hull is stretched to reach the tail.
    static func crashPiece(_ name: String, length: Double,
                           stretch: Double = 1) -> (size: CGSize, height: Double) {
        let s = sprite(name)
        let m = length / s.opaque.width
        let my = m / stretch
        return (CGSize(width: s.size.width * m, height: s.size.height * my), s.opaque.height * my)
    }
}
