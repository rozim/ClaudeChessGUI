import SwiftUI

/// Top-level view: the interactive chess board, the move list, and the engine
/// analysis pane, plus access to the engine configuration dialog.
struct ContentView: View {
    @StateObject private var session = EngineSession()
    @StateObject private var game = GameController()
    @State private var showEngineConfig = false
    /// Last-used engine path, shared with the configuration dialog.
    @AppStorage("enginePath") private var enginePath: String = ""

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()

            // Row 1: board on the left, moves pane on the right.
            HSplitView {
                VStack(spacing: 6) {
                    BoardView(controller: game)
                        .padding(8)
                    Text(game.statusText)
                        .font(.callout).bold()
                        .foregroundStyle(game.isGameOver ? .red : .primary)
                }
                .frame(minWidth: 320, minHeight: 360)

                MovesView(moves: game.moveHistory)
                    .frame(minWidth: 170)
            }
            .frame(minHeight: 380)

            Divider()

            // Row 2: engine analysis.
            AnalysisView(session: session)
                .frame(minHeight: 140)
        }
        .frame(minWidth: 680, minHeight: 600)
        .sheet(isPresented: $showEngineConfig) {
            EngineConfigView(session: session)
        }
        .onChange(of: session.state) { _, newState in
            if newState == .ready { requestAnalysis() }
        }
        .onChange(of: game.game) { _, _ in
            requestAnalysis()
        }
        .onAppear {
            let trimmed = enginePath.trimmingCharacters(in: .whitespacesAndNewlines)
            if session.state == .idle, !trimmed.isEmpty {
                session.start(path: trimmed)
            }
        }
    }

    /// Sends the current position to the engine for analysis, if connected.
    private func requestAnalysis() {
        guard session.isReady else { return }
        session.analyze(fen: game.fen, sideToMove: game.sideToMove)
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Button { showEngineConfig = true } label: {
                Label("Engine…", systemImage: "cpu")
            }

            Button { game.undo() } label: {
                Label("Undo", systemImage: "arrow.uturn.backward")
            }
            .disabled(game.moveHistory.isEmpty)

            Button { game.reset() } label: {
                Label("New Game", systemImage: "arrow.clockwise")
            }

            engineStatus
            Spacer()
        }
        .padding(8)
    }

    @ViewBuilder
    private var engineStatus: some View {
        switch session.state {
        case .ready:
            Label(session.name.isEmpty ? "Engine ready" : session.name,
                  systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green).font(.callout)
        case .starting:
            Label("Starting…", systemImage: "hourglass").font(.callout)
        case .failed:
            Label("Engine error", systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red).font(.callout)
        case .stopped:
            Label("Engine stopped", systemImage: "stop.circle")
                .foregroundStyle(.secondary).font(.callout)
        case .idle:
            Label("No engine", systemImage: "cpu")
                .foregroundStyle(.secondary).font(.callout)
        }
    }
}

/// The move list, shown as numbered pairs in coordinate (UCI) notation.
private struct MovesView: View {
    let moves: [Move]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Moves").font(.headline)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("\(index + 1).").foregroundStyle(.secondary)
                                    .frame(width: 28, alignment: .trailing)
                                Text(row.white).frame(width: 56, alignment: .leading)
                                Text(row.black ?? "").frame(width: 56, alignment: .leading)
                            }
                            .font(.system(.callout, design: .monospaced))
                            .id(index)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onChange(of: rows.count) { _, count in
                    if count > 0 { proxy.scrollTo(count - 1, anchor: .bottom) }
                }
            }
            if moves.isEmpty {
                Text("Make a move to begin.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(8)
    }

    private var rows: [(white: String, black: String?)] {
        var result: [(String, String?)] = []
        var i = 0
        while i < moves.count {
            let white = moves[i].uci
            let black = i + 1 < moves.count ? moves[i + 1].uci : nil
            result.append((white, black))
            i += 2
        }
        return result
    }
}

/// Engine analysis pane: a one-line summary of the current best line plus a
/// scrolling transcript of raw engine output.
private struct AnalysisView: View {
    @ObservedObject var session: EngineSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Analysis").font(.headline)
                Spacer()
                if let move = session.bestMove {
                    Text("best: \(move)").font(.callout).monospaced()
                        .foregroundStyle(.secondary)
                }
            }

            summaryLine
            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(session.transcript.enumerated()), id: \.offset) { item in
                            Text(item.element)
                                .font(.system(.caption, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(item.offset)
                        }
                    }
                }
                .onChange(of: session.transcript.count) { _, count in
                    if count > 0 { proxy.scrollTo(count - 1, anchor: .bottom) }
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .padding(8)
    }

    @ViewBuilder
    private var summaryLine: some View {
        if let info = session.latestInfo {
            HStack(spacing: 14) {
                if let depth = info.depth { Text("depth \(depth)").monospacedDigit() }
                if let score = info.scoreText(sideToMove: session.sideToMove) {
                    Text(score).bold().monospacedDigit()
                }
                if !info.pv.isEmpty {
                    Text(info.pv.prefix(10).joined(separator: " "))
                        .lineLimit(1).truncationMode(.tail)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.callout)
        } else {
            Text(session.isReady ? "Analysing…" : "Connect an engine to see analysis.")
                .foregroundStyle(.secondary).font(.callout)
        }
    }
}

#Preview {
    ContentView()
}
