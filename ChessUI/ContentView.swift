import SwiftUI

/// Top-level view. For step 1 it simply hosts the chess board. The PGN-moves
/// pane and engine-analysis pane described in CLAUDE.md will be added in later
/// steps.
struct ContentView: View {
    var body: some View {
        BoardView()
            .padding()
            .frame(minWidth: 400, minHeight: 400)
    }
}

#Preview {
    ContentView()
}
