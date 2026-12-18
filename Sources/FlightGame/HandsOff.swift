import Foundation
import FlightCore

/// The hangar's "will it fly?" check. For each slider position it throws the
/// build off the cliff with nobody on the stick, through the same physics as
/// the game, and sorts what happens into the stability meter's words. So the
/// red and orange on the ballast track move when he swaps a part, because
/// the plane really does fly differently.
public enum HandsOff {
    /// Slider positions checked, forward to aft every 5 mm.
    public static let step = 0.005
    public static var samples: [Double] {
        let range = Catalog.ballastRange
        let count = Int(((range.upperBound - range.lowerBound) / step).rounded()) + 1
        return (0 ..< count).map { range.lowerBound + Double($0) * step }
    }

    /// Long enough for the slowest glide down from the cliff.
    static let maxSeconds = 60.0
    static let dt = 1.0 / 60.0
    /// Slowing below this much of the stall speed counts as porpoising,
    /// after three seconds' settling from the throw (and once the motor has
    /// stopped, since a climb under power slows it down on purpose).
    static let porpoiseMargin = 1.08

    /// What a hands-off throw of this build does with the slider here.
    public static func stability(of build: PlaneBuild, ballast: Double) -> Ballast.Stability {
        let airframe = Catalog.airframe(for: build, ballast: ballast)
        let powered = airframe.thrust
        var sim = Simulator(airframe: airframe)
        var s = FlightState.launched(from: 0, Catalog.launchAltitude,
                                     speed: Catalog.launchSpeed, angle: 0)
        var t = 0.0
        var maxPitch = 0.0
        var minSpeed = Double.infinity
        let settle = 3 + (powered > 0 ? Catalog.motorSeconds : 0)
        while t < maxSeconds && s.y > 0 {
            sim.airframe.thrust = t < Catalog.motorSeconds ? powered : 0
            s = sim.step(s, dt: dt).state
            t += dt
            maxPitch = max(maxPitch, abs(s.pitch))
            if t > settle { minSpeed = min(minSpeed, s.speed) }
        }
        if maxPitch > .pi / 2 { return .tumbles }
        let porpoises = minSpeed < porpoiseMargin * airframe.stallSpeed
        if porpoises { return .twitchy }
        let gentle = Touchdown.isGentle(sinkRate: -s.velocityY, pitch: s.pitch, speed: s.speed)
        return gentle ? .steady : .dives
    }

    /// The check at every slider position, in `samples` order.
    public static func bands(for build: PlaneBuild) -> [Ballast.Stability] {
        samples.map { stability(of: build, ballast: $0) }
    }

    /// The reading for a slider position from a precomputed set of bands.
    public static func reading(_ bands: [Ballast.Stability], at ballast: Double) -> Ballast.Stability {
        guard !bands.isEmpty else { return .steady }
        let i = Int(((ballast - Catalog.ballastRange.lowerBound) / step).rounded())
        return bands[min(max(i, 0), bands.count - 1)]
    }

    /// The steady stretch's middle, where a fresh build starts: the safest
    /// place for the slider. Nil if nothing is steady.
    public static func middleOfSteady(_ bands: [Ballast.Stability]) -> Double? {
        let all = samples
        var best: (start: Int, length: Int)?
        var i = 0
        while i < bands.count {
            guard bands[i] == .steady else { i += 1; continue }
            var j = i
            while j < bands.count && bands[j] == .steady { j += 1 }
            if j - i > (best?.length ?? 0) { best = (i, j - i) }
            i = j
        }
        guard let best else { return nil }
        return all[best.start + best.length / 2]
    }
}
