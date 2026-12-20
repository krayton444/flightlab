import SwiftUI
import FlightCore

extension PlaneArt {
    /// Draws the plane's pieces into a SwiftUI canvas, the same sprites the
    /// flight scene uses. `point` turns body-frame metres into canvas points
    /// (y down); `unit` is points per metre. Pieces with no colour given for
    /// their paint are drawn as the bare white art.
    static func draw(_ pieces: [Piece], in context: GraphicsContext, unit: Double,
                     point: (Double, Double) -> CGPoint, body: Color?, wing: Color?) {
        for piece in pieces {
            var ctx = context
            let p = point(piece.position.x, piece.position.y)
            ctx.translateBy(x: p.x, y: p.y)
            ctx.rotate(by: .radians(-piece.rotation))
            let colour: Color?
            switch piece.paint {
            case .body: colour = body
            case .wing: colour = wing
            case .none: colour = nil
            }
            if let colour { ctx.addFilter(.colorMultiply(colour)) }
            let w = piece.size.width * unit, h = piece.size.height * unit
            ctx.draw(Image(piece.image),
                     in: CGRect(x: -piece.anchor.x * w, y: -(1 - piece.anchor.y) * h, width: w, height: h))
        }
    }
}
