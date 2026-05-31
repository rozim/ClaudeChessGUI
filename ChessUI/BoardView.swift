import SwiftUI

/// Renders an 8x8 chess board with alternating light/dark squares, coordinate
/// labels (files a-h along the bottom, ranks 1-8 down the side), and the pieces
/// of a `Position`.
///
/// The board is drawn from White's perspective: rank 8 at the top, rank 1 at
/// the bottom, file a on the left.
struct BoardView: View {
    /// The pieces to draw. Defaults to the standard starting position so the
    /// board is populated as soon as the app launches.
    var position: Position = .standard

    /// Classic "wood" board colors.
    private let lightColor = Color(red: 0.93, green: 0.85, blue: 0.71)
    private let darkColor = Color(red: 0.71, green: 0.53, blue: 0.39)

    var body: some View {
        GeometryReader { geo in
            let boardSize = min(geo.size.width, geo.size.height)
            let squareSize = boardSize / 8

            // row 0 is drawn at the top and corresponds to rank 8.
            VStack(spacing: 0) {
                ForEach(0..<8, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<8, id: \.self) { col in
                            squareView(row: row, col: col, size: squareSize)
                        }
                    }
                }
            }
            .frame(width: boardSize, height: boardSize)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func squareView(row: Int, col: Int, size: CGFloat) -> some View {
        let file = col
        let rank = 7 - row
        let square = Square(file: file, rank: rank)
        let fill = square.color == .light ? lightColor : darkColor
        // Coordinate labels are tinted with the opposite square color so they
        // stay legible.
        let labelColor = square.color == .light ? darkColor : lightColor

        return Rectangle()
            .fill(fill)
            .frame(width: size, height: size)
            .overlay {
                // The piece, if any, scaled to sit inside the square with a
                // small margin.
                if let piece = position.piece(at: square) {
                    Image(piece.assetName)
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.06)
                        .accessibilityLabel(Text(square.algebraic))
                }
            }
            .overlay(alignment: .topLeading) {
                // Rank numbers on the left-most file.
                if file == 0 {
                    Text("\(square.rankNumber)")
                        .font(.system(size: max(8, size * 0.18), weight: .semibold))
                        .foregroundStyle(labelColor)
                        .padding(2)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                // File letters on the bottom rank.
                if rank == 0 {
                    Text(String(square.fileLetter))
                        .font(.system(size: max(8, size * 0.18), weight: .semibold))
                        .foregroundStyle(labelColor)
                        .padding(2)
                }
            }
    }
}

#Preview {
    BoardView()
        .frame(width: 480, height: 480)
}
