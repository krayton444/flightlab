import SpriteKit
import SwiftUI

/// How each player colour is drawn: bright enough for a ghost glider seen
/// through at half strength against the sky and the grass, and dark enough
/// for white text on a chip. Orange is left out on purpose: it is the
/// launch marker's and the Throw button's colour.
extension PlayerColour {
    private var rgb: (r: Double, g: Double, b: Double) {
        switch self {
        case .blue: (0.13, 0.45, 0.95)
        case .green: (0.12, 0.68, 0.28)
        case .purple: (0.58, 0.30, 0.90)
        case .pink: (0.93, 0.30, 0.62)
        case .yellow: (0.92, 0.74, 0.05)
        case .teal: (0.0, 0.62, 0.66)
        }
    }

    var skColour: SKColor { SKColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1) }
    var colour: Color { Color(red: rgb.r, green: rgb.g, blue: rgb.b) }
}
