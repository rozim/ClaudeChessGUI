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

    @Published private(set) var state: State = .idle
    @Published private(set) var name: String = ""
    @Published private(set) var author: String = ""
    @Published private(set) var options: [UCIOption] = []

    /// Latest analysis line (the engine's current best line).
    @Published private(set) var latestInfo: UCIInfo?
    @Published private(set) var bestMove: String?
    /// Side to move for the position being analysed (for score orientation).
    @Published private(set) var sideToMove: PieceColor = .white

    /// Rolling transcript of raw engine output, for the analysis pane / debugging.
    @Published private(set) var transcript: [String] = []
    private let transcriptLimit = 500

    private var engine: UCIEngine?
    /// The position to (re)start analysing once the engine reports ready.
    private var pendingFEN: String?
    private var analysing = false

    var isReady: Bool { state == .ready }

    // MARK: - Lifecycle

    /// Validates the path, launches the engine, and begins the UCI handshake.
    func start(path: String) {
        stop()
        name = ""; author = ""; options = []
        latestInfo = nil; bestMove = nil; transcript = []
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
        pendingFEN = nil
        engine?.stop()
        engine = nil
        if state != .idle && state != .failed("") {
            // Only report "stopped" if we were actually running.
            if case .failed = state {} else { state = .stopped }
        }
    }

    // MARK: - Analysis

    /// Sets the position to analyse. Starts immediately if the engine is ready,
    /// otherwise remembers it until the handshake completes.
    func analyze(fen: String, sideToMove: PieceColor) {
        self.sideToMove = sideToMove
        pendingFEN = fen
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
        guard let fen = pendingFEN, let engine else { return }
        latestInfo = nil
        bestMove = nil
        engine.send("position fen \(fen)")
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
                if pendingFEN != nil { startAnalysingPending() }
            }
        } else if let info = UCIProtocol.parseInfo(line) {
            latestInfo = info
        } else if let move = UCIProtocol.parseBestMove(line) {
            bestMove = move
            analysing = false
        }
    }

    private func handleTermination() {
        analysing = false
        engine = nil
        if case .failed = state { return }
        state = .stopped
    }
}
