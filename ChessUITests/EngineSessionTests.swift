import XCTest

@MainActor
final class EngineSessionTests: XCTestCase {

    private func stockfishPath() throws -> String {
        let candidates = ["/usr/local/bin/stockfish", "/opt/homebrew/bin/stockfish"]
        guard let path = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            throw XCTSkip("No Stockfish binary found; skipping EngineSession integration test.")
        }
        return path
    }

    /// Polls `condition` on the main actor until it holds or the timeout elapses.
    private func waitUntil(_ description: String, timeout: TimeInterval = 10,
                           _ condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return XCTFail("timed out waiting for \(description)") }
            try await Task.sleep(nanoseconds: 40_000_000)
        }
    }

    /// Reproduces the "Analyzing… forever" bug: after several moves the engine
    /// must keep producing analysis for each new position (it would deadlock if
    /// the previous infinite search were not stopped before re-searching).
    func testReanalysisAcrossMovesKeepsProducingOutput() async throws {
        let path = try stockfishPath()
        let session = EngineSession()
        session.start(path: path)
        try await waitUntil("engine ready", timeout: 15) { session.isReady }

        var state = GameState.standard
        session.analyze(state: state)
        try await waitUntil("initial analysis") { session.analysis != nil }

        // Play a handful of moves, re-analyzing after each. `analyze` clears
        // `analysis` to nil, so a fresh non-nil line proves the engine answered.
        for uci in ["e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "g8f6"] {
            guard let move = Move(uci: uci) else { return XCTFail("bad uci \(uci)") }
            state = state.make(move)
            session.analyze(state: state)
            try await waitUntil("analysis after \(uci)") { session.analysis != nil }
            XCTAssertFalse(session.analysis?.pvSAN.isEmpty ?? true, "expected a PV after \(uci)")
        }

        session.stop()
    }
}
