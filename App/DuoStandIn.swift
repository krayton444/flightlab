import SwiftUI

/// CI only: the game in a window the size of one of the iPhone Duo's screens,
/// for checking the layouts before there is a Duo simulator on the build
/// servers (they stop at Xcode 26.6; the Duo needs Xcode 27.1). Started by
/// `-FLDemo duo`, on a large iPad simulator, which has room round the window.
///
/// The sizes are the Duo's screens in points. The safe areas are guesses,
/// made on the awkward side: Apple says the Dynamic Island runs down the side
/// of either screen, so upright there is a 56-point band down one long edge,
/// and turned sideways that band is along the top. The bands are tinted red
/// and the island drawn in, so the screenshots show what they cover.
///
/// A posture change resizes the same window with the same game in it, which
/// is what a fold does as far as the layout can tell. It can't prove what the
/// Duo does underneath when its window moves between screens; only the phone
/// can.
///
/// Not reachable in normal use.
@MainActor
@Observable
final class DuoStandIn {
    enum Posture: String, CaseIterable {
        case outerUpright, outerSideways, innerUpright, innerSideways, innerSplit

        /// Points. Outer 5.4 in, 466 x 678; inner 7.6 in, 669 x 951; one
        /// side of Split View on the inner screen held sideways, 469 x 669.
        var size: CGSize {
            switch self {
            case .outerUpright: CGSize(width: 466, height: 678)
            case .outerSideways: CGSize(width: 678, height: 466)
            case .innerUpright: CGSize(width: 669, height: 951)
            case .innerSideways: CGSize(width: 951, height: 669)
            case .innerSplit: CGSize(width: 469, height: 669)
            }
        }

        /// Guessed, see above. Upright the island's band is on the right of
        /// the outer screen and the left of the inner one, so both sides get
        /// tried.
        var insets: EdgeInsets {
            switch self {
            case .outerUpright: EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 56)
            case .innerUpright: EdgeInsets(top: 0, leading: 56, bottom: 34, trailing: 0)
            case .outerSideways, .innerSideways, .innerSplit:
                EdgeInsets(top: 56, leading: 0, bottom: 21, trailing: 0)
            }
        }

        /// What Apple gives: the outer screen like any iPhone, the inner one
        /// regular both ways. One side of Split View is a guess.
        var horizontal: UserInterfaceSizeClass {
            switch self {
            case .outerUpright, .outerSideways, .innerSplit: .compact
            case .innerUpright, .innerSideways: .regular
            }
        }

        var vertical: UserInterfaceSizeClass {
            self == .outerSideways ? .compact : .regular
        }

        var title: String {
            switch self {
            case .outerUpright: "Duo stand-in: outer screen, upright, 466 × 678"
            case .outerSideways: "Duo stand-in: outer screen, sideways, 678 × 466"
            case .innerUpright: "Duo stand-in: inner screen, upright, 669 × 951"
            case .innerSideways: "Duo stand-in: inner screen, sideways, 951 × 669"
            case .innerSplit: "Duo stand-in: Split View, half the inner screen, 469 × 669"
            }
        }
    }

    var posture: Posture

    init(posture: Posture) {
        self.posture = posture
    }

    static let shared: DuoStandIn? = {
        guard UserDefaults.standard.string(forKey: "FLDemo") == "duo" else { return nil }
        let start = UserDefaults.standard.string(forKey: "FLDuo").flatMap { Posture(rawValue: $0) } ?? .outerUpright
        return DuoStandIn(posture: start)
    }()
}

struct DuoStandInView: View {
    let model: GameModel
    let standIn: DuoStandIn

    var body: some View {
        let posture = standIn.posture
        ZStack {
            Color(white: 0.1).ignoresSafeArea()
            VStack(spacing: 14) {
                ContentView(model: model)
                    .environment(\.horizontalSizeClass, posture.horizontal)
                    .environment(\.verticalSizeClass, posture.vertical)
                    .safeAreaPadding(posture.insets)
                    .overlay { UnsafeBands(insets: posture.insets).allowsHitTesting(false) }
                    .frame(width: posture.size.width, height: posture.size.height)
                    .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                Text(posture.title)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85))
            }
        }
    }
}

/// The guessed unsafe bands, tinted, with the island drawn in the widest.
private struct UnsafeBands: View {
    let insets: EdgeInsets

    var body: some View {
        Canvas { context, size in
            let bands = [
                CGRect(x: 0, y: 0, width: size.width, height: insets.top),
                CGRect(x: 0, y: size.height - insets.bottom, width: size.width, height: insets.bottom),
                CGRect(x: 0, y: 0, width: insets.leading, height: size.height),
                CGRect(x: size.width - insets.trailing, y: 0, width: insets.trailing, height: size.height),
            ]
            for band in bands where band.width > 0 && band.height > 0 {
                context.fill(Path(band), with: .color(.red.opacity(0.16)))
            }
            let island: CGRect
            if insets.leading >= 40 {
                island = CGRect(x: insets.leading / 2 - 18, y: size.height / 2 - 63, width: 36, height: 126)
            } else if insets.trailing >= 40 {
                island = CGRect(x: size.width - insets.trailing / 2 - 18, y: size.height / 2 - 63,
                                width: 36, height: 126)
            } else if insets.top >= 40 {
                island = CGRect(x: size.width / 2 - 63, y: insets.top / 2 - 18, width: 126, height: 36)
            } else {
                return
            }
            context.fill(Path(roundedRect: island, cornerRadius: 18), with: .color(.black))
        }
    }
}
