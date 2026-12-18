import Foundation
import FlightCore

/// One recorded simulation step: everything the replay needs to redraw it.
struct RecordedFrame {
    let time: Double
    let frame: SimulationFrame
    let stick: Double
    let elevator: Double

    var wing: PanelDiagnostic? {
        frame.diagnostics.first { $0.panelID == "wing" }
    }
}

/// CSV row for the CI demo, derived from a recorded frame.
struct FlightLogRow {
    let time: Double
    let x: Double
    let y: Double
    let speed: Double
    let pitchDegrees: Double
    let bodyAoADegrees: Double
    let wingAoADegrees: Double
    let wingStall: Double
    let stick: Double
    let elevatorDegrees: Double

    init(_ r: RecordedFrame) {
        time = r.time
        x = r.frame.state.x
        y = r.frame.state.y
        speed = r.frame.state.speed
        pitchDegrees = r.frame.state.pitch * 180 / .pi
        bodyAoADegrees = r.frame.angleOfAttack * 180 / .pi
        wingAoADegrees = (r.wing?.angleOfAttack ?? 0) * 180 / .pi
        wingStall = r.wing?.stallSeverity ?? 0
        stick = r.stick
        elevatorDegrees = r.elevator * 180 / .pi
    }
}
