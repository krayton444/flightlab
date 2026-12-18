import XCTest
@testable import FlightGame

final class PlayersTests: XCTestCase {
    private func run(_ distance: Double, duration: Double = 10) -> GhostRun {
        let samples = stride(from: 0.0, through: duration, by: 0.5).map {
            GhostSample(t: $0, x: distance * $0 / duration, y: 30 * (1 - $0 / duration), pitch: -0.05)
        }
        return GhostRun(samples: samples, distance: distance)
    }

    func testGhostPoseInterpolates() {
        let ghost = GhostRun(samples: [GhostSample(t: 0, x: 0, y: 30, pitch: 0),
                                       GhostSample(t: 2, x: 20, y: 26, pitch: -0.2)], distance: 20)
        let mid = ghost.pose(at: 0.5)!
        XCTAssertEqual(mid.x, 5, accuracy: 1e-9)
        XCTAssertEqual(mid.y, 29, accuracy: 1e-9)
        XCTAssertEqual(mid.pitch, -0.05, accuracy: 1e-9)
        XCTAssertEqual(ghost.duration, 2)
    }

    /// Before the throw it waits on the cliff; after touchdown it stays put.
    func testGhostPoseHoldsAtEitherEnd() {
        let ghost = run(300)
        XCTAssertEqual(ghost.pose(at: -1)!.x, 0)
        XCTAssertEqual(ghost.pose(at: 99)!.x, 300, accuracy: 1e-9)
        XCTAssertNil(GhostRun(samples: [], distance: 0).pose(at: 1))
    }

    func testGhostPoseFindsTheRightPairInALongRun() {
        let ghost = run(378, duration: 38)
        for t in stride(from: 0.0, through: 38, by: 0.37) {
            XCTAssertEqual(ghost.pose(at: t)!.x, 378 * t / 38, accuracy: 1e-9, "at \(t) s")
        }
    }

    func testGhostRunRoundTripsThroughJSON() throws {
        let ghost = run(250)
        let decoded = try JSONDecoder().decode(GhostRun.self, from: JSONEncoder().encode(ghost))
        XCTAssertEqual(decoded, ghost)
    }

    func testPlayersGetDifferentColours() {
        for n in 1 ... 4 {
            let match = Match(playerCount: n)
            XCTAssertEqual(match.players.count, n)
            XCTAssertEqual(Set(match.players.map(\.colour)).count, n)
        }
        XCTAssertEqual(Match(playerCount: 9).players.count, 4)
        XCTAssertEqual(Match(playerCount: 0).players.count, 1)
    }

    func testChosenColoursAreKept() {
        let match = Match(playerCount: 3, colours: [.teal, .teal, .pink])
        XCTAssertEqual(match.players.map(\.colour), [.teal, .pink, .blue])
    }

    func testTurnsGoRoundAndCountRounds() {
        var match = Match(playerCount: 3)
        XCTAssertEqual(match.current, 0)
        XCTAssertEqual(match.nextPlayer.colour, match.players[1].colour)
        match.passTurn()
        match.passTurn()
        XCTAssertTrue(match.isLastInRound)
        XCTAssertEqual(match.round, 1)
        match.passTurn()
        XCTAssertEqual(match.current, 0)
        XCTAssertEqual(match.round, 2)
    }

    func testOnlyAFartherFlightReplacesTheGhost() {
        var match = Match(playerCount: 1)
        XCTAssertTrue(match.record(run(200)))
        XCTAssertFalse(match.record(run(150)))
        XCTAssertFalse(match.record(run(200)))
        XCTAssertEqual(match.currentPlayer.best?.distance, 200)
        XCTAssertTrue(match.record(run(260)))
        XCTAssertEqual(match.currentPlayer.best?.distance, 260)
        XCTAssertEqual(match.currentPlayer.flights, 4)
    }

    /// Alone he races his own best; with others he races theirs, not his.
    func testWhichGhostsAreRaced() {
        var solo = Match(playerCount: 1)
        XCTAssertTrue(solo.ghosts.isEmpty)
        solo.record(run(300))
        XCTAssertEqual(solo.ghosts.map(\.player), [0])

        var match = Match(playerCount: 3)
        match.record(run(300))
        match.passTurn()
        XCTAssertEqual(match.ghosts.map(\.player), [0])
        match.record(run(250))
        match.passTurn()
        XCTAssertEqual(match.ghosts.map(\.player), [0, 1])
        match.passTurn()
        XCTAssertEqual(match.ghosts.map(\.player), [1])
    }

    func testLeadersAndTies() {
        var match = Match(playerCount: 3)
        XCTAssertEqual(match.leaders, [])
        match.record(run(300))
        match.passTurn()
        match.record(run(350))
        XCTAssertEqual(match.leaders, [1])
        match.passTurn()
        match.record(run(350))
        XCTAssertEqual(match.leaders, [1, 2])
    }

    func testRoundWinnerIsTheFarthestFlightOfThatRound() {
        var match = Match(playerCount: 2)
        match.record(run(400))
        match.passTurn()
        match.record(run(100))
        XCTAssertEqual(match.roundLeaders, [0])
        match.passTurn()
        XCTAssertEqual(match.round, 2)
        XCTAssertEqual(match.roundLeaders, [])
        match.record(run(150))
        match.passTurn()
        match.record(run(300))
        // Green flew farthest this round; Blue still has the best flight.
        XCTAssertEqual(match.roundLeaders, [1])
        XCTAssertEqual(match.leaders, [0])
    }

    func testColourCycleReachesEveryFreeColour() {
        var match = Match(playerCount: 3)   // blue, green, purple
        var seen: Set<PlayerColour> = [match.players[0].colour]
        for _ in 0 ..< PlayerColour.allCases.count {
            match.cycleColour(of: 0)
            seen.insert(match.players[0].colour)
        }
        let free = Set(PlayerColour.allCases).subtracting([match.players[1].colour, match.players[2].colour])
        XCTAssertEqual(seen, free)
    }

    func testColourCycleSkipsTakenColours() {
        var match = Match(playerCount: 2)   // blue, green
        match.cycleColour(of: 0)
        XCTAssertEqual(match.players[0].colour, .purple)
        for _ in 0 ..< 20 {
            match.cycleColour(of: 0)
            XCTAssertNotEqual(match.players[0].colour, match.players[1].colour)
        }
    }

    func testStartOverKeepsColoursAndClearsScores() {
        var match = Match(playerCount: 2, colours: [.pink, .teal])
        match.record(run(300))
        match.passTurn()
        match.passTurn()
        match.startOver()
        XCTAssertEqual(match.players.map(\.colour), [.pink, .teal])
        XCTAssertNil(match.players[0].best)
        XCTAssertEqual(match.round, 1)
        XCTAssertEqual(match.current, 0)
    }
}
