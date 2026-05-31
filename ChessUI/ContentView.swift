import SwiftUI

/// Top-level view: the chess board, a placeholder moves pane, and the engine
/// analysis pane, plus access to the engine configuration dialog.
struct ContentView: View {
    @StateObject private var session = EngineSession()
    @State private var showEngineConfig = false
    /// Last-used engine path, shared with the configuration dialog.
    @AppStorage("enginePath") private var enginePath: String = ""

    /// The position shown on the board. Fixed to the start position until drag
    /// and drop arrives in step 3.
    private let position = Position.standard

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()

            // Row 1: board on the left, moves pane on the right.
            HSplitView {
                BoardView(position: position)
                    .padding(8)
                    .frame(minWidth: 320, minHeight: 320)

                MovesPlaceholderView()
                    .frame(minWidth: 160)
            }
            .frame(minHeight: 340)

            Divider()

            // Row 2: engine analysis.
            AnalysisView(session: session)
                .frame(minHeight: 140)
        }
        .frame(minWidth: 640, minHeight: 560)
        .sheet(isPresented: $showEngineConfig) {
            EngineConfigView(session: session)
        }
        .onChange(of: session.state) { _, newState in
            // Once the engine is ready, analyse the current position.
            if newState == .ready {
                session.analyze(fen: position.fen(), sideToMove: .white)
            }
        }
        .onAppear {
            // Reconnect to the last-used engine, if one was configured.
            let trimmed = enginePath.trimmingCharacters(in: .whitespacesAndNewlines)
            if session.state == .idle, !trimmed.isEmpty {
                session.start(path: trimmed)
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Button {
                showEngineConfig = true
            } label: {
                Label("Engine…", systemImage: "cpu")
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
                .foregroundStyle(.green)
                .font(.callout)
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

/// Placeholder for the PGN moves pane (implemented in a later step).
private struct MovesPlaceholderView: View {
    var body: some View {
        VStack {
            Text("Moves").font(.headline)
            Spacer()
            Text("PGN move list coming soon")
                .foregroundStyle(.secondary)
                .font(.caption)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(8)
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
                if let depth = info.depth {
                    Text("depth \(depth)").monospacedDigit()
                }
                if let score = info.scoreText(sideToMove: session.sideToMove) {
                    Text(score).bold().monospacedDigit()
                }
                if !info.pv.isEmpty {
                    Text(info.pv.prefix(8).joined(separator: " "))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.callout)
        } else {
            Text(session.isReady ? "Analysing…" : "Connect an engine to see analysis.")
                .foregroundStyle(.secondary)
                .font(.callout)
        }
    }
}

#Preview {
    ContentView()
}
