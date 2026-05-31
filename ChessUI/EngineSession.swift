import Foundation
import Combine

/// Observable view-model that owns a `UCIEngine`, performs the UCI handshake,
/// exposes the engine's identity/options, and accumulates analysis output.
///
/// `@MainActor` guarantees all published state is mutated on the main thread;
/// engine callbacks (which arrive on a background queue) hop back via `Task`.
@MainActor
final class EngineSession: ObservableObject {

    enum State: Equatable {
        case idle
        case starting
        case ready
        case failed(String)
        case stopped
    }

    /// A principal-variation analysis line, ready for display: depth, score, and
    /// the PV already converted to SAN with move numbering.
    struct AnalysisLine: Equatable {
        var depth: Int?
        var scoreText: String?
        var pvSAN: [String]
        var startMoveNumber: Int
        var startSide: PieceColor

        /// The PV formatted with move numbers, e.g. "1.d4 d5 2.c4 e6 ...".
        var numberedPV: String {
            var parts: [String] = []
            var moveNumber = startMoveNumber
            var side = startSide
            for (i, san) in pvSAN.enumerated() {
                if side == .white {
                    parts.append("\(moveNumber).\(san)")
                    side = .black
                } else {
                    parts.append(i == 0 ? "\(moveNumber)…\(san)" : san)
                    side = .white
                    moveNumber += 1
                }
            }
            return parts.joined(separator: " ")
        }
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var name: String = ""
    @Published private(set) var author: String = ""
    @Published private(set) var options: [UCIOption] = []

    /// Current best analysis line (only PV-bearing info lines update this).
    @Published private(set) var analysis: AnalysisLine?
    @Published private(set) var bestMove: String?

    /// Rolling transcript of raw engine output, for debugging.
    @Published private(set) var transcript: [String] = []
    private let transcriptLimit = 500

    private var engine: UCIEngine?
    /// The position to (re)start analysing once the engine reports ready.
    private var analyzedState: GameState?
    private var analysing = false

    var isReady: Bool { state == .ready }

    // MARK: - Lifecycle

    /// Validates the path, launches the engine, and begins the UCI handshake.
    func start(path: String) {
        stop()
        name = ""; author = ""; options = []
        analysis = nil; bestMove = nil; transcript = []
        state = .starting

        let engine = UCIEngine(
            onLine: { [weak self] line in
                Task { @MainActor in self?.handle(line) }
            },
            onTerminate: { [weak self] in
                Task { @MainActor in self?.handleTermination() }
            }
        )
        self.engine = engine

        switch engine.start(path: path) {
        case .failure(let error):
            self.engine = nil
            state = .failed(error.message)
        case .success:
            engine.send("uci")
        }
    }

    /// Stops any analysis and shuts the engine down.
    func stop() {
        analysing = false
        analyzedState = nil
        engine?.stop()
        engine = nil
        if state != .idle && state != .failed("") {
            // Only report "stopped" if we were actually running.
            if case .failed = state {} else { state = .stopped }
        }
    }

    // MARK: - Analysis

    /// Sets the position to analyse. Starts immediately if the engine is ready,
    /// otherwise remembers it until the handshake completes. The full state is
    /// kept so PV moves can be converted to SAN.
    func analyze(state: GameState) {
        analyzedState = state
        if isReady {
            // UCI requires stopping the current search before changing position.
            if analysing { engine?.send("stop") }
            startAnalysingPending()
        }
    }

    /// Tells the engine to stop searching (keeps the process alive).
    func stopAnalysing() {
        guard analysing else { return }
        engine?.send("stop")
        analysing = false
    }

    /// Applies a new value for an engine option.
    func setOption(name: String, value: String?) {
        if let value, !value.isEmpty {
            engine?.send("setoption name \(name) value \(value)")
        } else {
            engine?.send("setoption name \(name)")
        }
    }

    // MARK: - Engine I/O

    private func startAnalysingPending() {
        guard let state = analyzedState, let engine else { return }
        analysis = nil
        bestMove = nil
        engine.send("position fen \(state.fen())")
        engine.send("go infinite")
        analysing = true
    }

    private func handle(_ line: String) {
        transcript.append(line)
        if transcript.count > transcriptLimit {
            transcript.removeFirst(transcript.count - transcriptLimit)
        }

        if let id = UCIProtocol.parseID(line) {
            switch id.0 {
            case .name: name = id.1
            case .author: author = id.1
            }
        } else if let option = UCIProtocol.parseOption(line) {
            options.append(option)
        } else if line == "uciok" {
            engine?.send("isready")
        } else if line == "readyok" {
            if state == .starting {
                state = .ready
                if analyzedState != nil { startAnalysingPending() }
            }
        } else if let info = UCIProtocol.parseInfo(line), !info.pv.isEmpty {
            // Per step 4: only examine info lines that carry a "pv" token.
            updateAnalysis(from: info)
        } else if let move = UCIProtocol.parseBestMove(line) {
            bestMove = move
            analysing = false
        }
    }

    /// Builds the displayable analysis line, converting the PV (UCI moves) to
    /// SAN from the analysed position.
    private func updateAnalysis(from info: UCIInfo) {
        guard let state = analyzedState else { return }
        analysis = AnalysisLine(
            depth: info.depth,
            scoreText: info.scoreText(sideToMove: state.sideToMove),
            pvSAN: state.sanLine(forUCIMoves: info.pv),
            startMoveNumber: state.fullmoveNumber,
            startSide: state.sideToMove
        )
    }

    private func handleTermination() {
        analysing = false
        engine = nil
        if case .failed = state { return }
        state = .stopped
    }
}
