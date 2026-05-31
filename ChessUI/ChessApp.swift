import SwiftUI

@main
struct ChessApp: App {
    var body: some Scene {
        WindowGroup("Chess") {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}
