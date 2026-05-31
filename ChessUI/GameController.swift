import Foundation
import Combine

/// Observable owner of the live game: holds the current `GameState`, applies
/// user moves (validating legality), and tracks history for undo.
@MainActor
final class GameController: ObservableObject {

    /// Outcome of attempting a user move.
    enum MoveResult: Equatable {
        case made
        case illegal
        case needsPromotion
    }

    @Published private(set) var game: GameState = .standard
    @Published private(set) var moveHistory: [Move] = []
    /// SAN for each played move, recorded as the move is made (the SAN of a move
    /// depends on the position it was played in).
    @Published private(set) var sanHistory: [String] = []
    private var stateHistory: [GameState] = []

    var position: Position { game.position }
    var fen: String { game.fen() }
    var sideToMove: PieceColor { game.sideToMove }
    var lastMove: Move? { moveHistory.last }

    func piece(at square: Square) -> Piece? { game.piece(at: square) }
    func legalMoves(from square: Square) -> [Move] { game.legalMoves(from: square) }

    /// The square of the side-to-move king when it is in check (for highlighting).
    var checkedKingSquare: Square? {
        game.isInCheck(sideToMove) ? game.kingSquare(of: sideToMove) : nil
    }

    var isGameOver: Bool { game.isCheckmate || game.isStalemate }

    var statusText: String {
        if game.isCheckmate {
            return "Checkmate — \(sideToMove == .white ? "Black" : "White") wins"
        }
        if game.isStalemate {
            return "Stalemate — draw"
        }
        let side = sideToMove == .white ? "White" : "Black"
        return game.isInCheck(sideToMove) ? "\(side) to move — check" : "\(side) to move"
    }

    /// Attempts to move from one square to another. If the move is a pawn
    /// promotion and no `promotion` piece is given, returns `.needsPromotion`
    /// without changing the game so the UI can ask which piece.
    @discardableResult
    func attemptMove(from: Square, to: Square, promotion: PieceKind? = nil) -> MoveResult {
        let candidates = game.legalMoves(from: from).filter { $0.to == to }
        guard !candidates.isEmpty else { return .illegal }

        let needsPromotion = candidates.contains { $0.promotion != nil }
        if needsPromotion {
            guard let promotion,
                  let move = candidates.first(where: { $0.promotion == promotion }) else {
                return .needsPromotion
            }
            apply(move)
            return .made
        }

        apply(candidates[0])
        return .made
    }

    func apply(_ move: Move) {
        // Compute SAN against the position *before* the move is made.
        let san = game.san(for: move) ?? move.uci
        stateHistory.append(game)
        game = game.make(move)
        moveHistory.append(move)
        sanHistory.append(san)
    }

    func undo() {
        guard let previous = stateHistory.popLast() else { return }
        game = previous
        if !moveHistory.isEmpty { moveHistory.removeLast() }
        if !sanHistory.isEmpty { sanHistory.removeLast() }
    }

    func reset() {
        game = .standard
        moveHistory = []
        sanHistory = []
        stateHistory = []
    }

    /// Replaces the game with the position described by `fen`. Returns false
    /// (leaving the game unchanged) if the FEN is invalid.
    @discardableResult
    func load(fen: String) -> Bool {
        guard let state = GameState(fen: fen) else { return false }
        game = state
        moveHistory = []
        sanHistory = []
        stateHistory = []
        return true
    }
}
