import Foundation

/// The color of a chess piece / the side to move.
public enum PieceColor: String, Equatable, CaseIterable {
    case white = "w"
    case black = "b"
}

/// The six kinds of chess piece. Raw values are the standard one-letter
/// abbreviations used in algebraic notation (N for knight).
public enum PieceKind: String, Equatable, CaseIterable {
    case king = "K"
    case queen = "Q"
    case rook = "R"
    case bishop = "B"
    case knight = "N"
    case pawn = "P"
}

/// A chess piece: a color and a kind.
public struct Piece: Equatable, Hashable {
    public let color: PieceColor
    public let kind: PieceKind

    public init(color: PieceColor, kind: PieceKind) {
        self.color = color
        self.kind = kind
    }

    /// The name of the image asset for this piece, e.g. "wK" (white king) or
    /// "bP" (black pawn). Matches the imageset names in Assets.xcassets.
    public var assetName: String {
        "\(color.rawValue)\(kind.rawValue)"
    }
}
