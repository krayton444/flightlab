import Foundation
import FlightCore

/// One row per simulation step, for the CI demo's CSV.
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

    init(time: Double, frame: SimulationFrame, stick: Double, elevator: Double) {
        let wing = frame.diagnostics.first { $0.panelID == "wing" }
        self.time = time
        x = frame.state.x
        y = frame.state.y
        speed = frame.state.speed
        pitchDegrees = frame.state.pitch * 180 / .pi
        bodyAoADegrees = frame.angleOfAttack * 180 / .pi
        wingAoADegrees = (wing?.angleOfAttack ?? 0) * 180 / .pi
        wingStall = wing?.stallSeverity ?? 0
        self.stick = stick
        elevatorDegrees = elevator * 180 / .pi
    }
}
