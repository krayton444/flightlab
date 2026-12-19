import Foundation
import FlightCore

/// A player's own aircraft: the parts, the paint and its name.
public struct Plane: Codable, Hashable, Sendable {
    /// Paint colours. No reds or oranges: those are how the replay shows a
    /// stalled wing and the danger end of the ballast track.
    public enum Paint: String, Codable, CaseIterable, Sendable {
        case blue, yellow, green, purple, pink, teal, white, black

        public var name: String { rawValue.capitalized }

        /// Red, green, blue, 0 to 1.
        public var rgb: (red: Double, green: Double, blue: Double) {
            switch self {
            case .blue: return (0.20, 0.45, 0.85)
            case .yellow: return (0.98, 0.82, 0.20)
            case .green: return (0.25, 0.68, 0.30)
            case .purple: return (0.55, 0.35, 0.80)
            case .pink: return (0.95, 0.45, 0.70)
            case .teal: return (0.10, 0.65, 0.65)
            case .white: return (0.95, 0.95, 0.95)
            case .black: return (0.18, 0.18, 0.22)
            }
        }
    }

    public static let maxNameLength = 14
    public static let defaultName = "Glider"

    public var name: String
    public var build: PlaneBuild
    public var bodyPaint: Paint
    public var wingPaint: Paint

    private enum CodingKeys: String, CodingKey {
        case name, build, bodyPaint, wingPaint
    }

    /// A saved plane goes through the same name rules as a new one.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try c.decode(String.self, forKey: .name),
                  build: try c.decode(PlaneBuild.self, forKey: .build),
                  bodyPaint: try c.decode(Paint.self, forKey: .bodyPaint),
                  wingPaint: try c.decode(Paint.self, forKey: .wingPaint))
    }

    public init(name: String = Plane.defaultName, build: PlaneBuild = .reference,
                bodyPaint: Paint = .blue, wingPaint: Paint = .yellow) {
        self.name = Plane.cleanName(name)
        self.build = build
        self.bodyPaint = bodyPaint
        self.wingPaint = wingPaint
    }

    /// The starting plane: the reference glider in its blue and yellow.
    public static let starter = Plane()

    /// A name fit to paint on the side: one line, no extra spaces, not too
    /// long, and never blank.
    public static func cleanName(_ raw: String) -> String {
        let words = raw.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
        let joined = words.joined(separator: " ")
        let trimmed = String(joined.prefix(maxNameLength)).trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? defaultName : trimmed
    }
}
