# Project Memory — ClaudeSwiftChessUI

A chess GUI in Swift/SwiftUI for macOS. No external dependencies. SVG chess pieces.

## Project type
- Native **Xcode project**: `ChessUI.xcodeproj` (objectVersion 56). NOT a Swift package.
- Two targets:
  - `ChessUI` — SwiftUI macOS app (`@main ChessApp`), product `ChessUI.app`.
  - `ChessUITests` — unit-test bundle (logic test; no TEST_HOST). It compiles the
    model file `Square.swift` directly, so tests run headlessly without launching
    the app.
- Shared scheme `ChessUI` (build/run app, runs `ChessUITests` for Test).

## Build instructions
The active Xcode is at `/Applications/Xcode.app` (Xcode 26.5, macOS 26.5 SDK,
Swift 6.3). `xcode-select -p` points there, but the plain CLI tools can resolve a
stale CommandLineTools SDK, so prefix commands with `DEVELOPER_DIR` to be safe:

```
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

# Build the app
xcodebuild -scheme ChessUI -destination 'platform=macOS' build

# Run the unit tests
xcodebuild -scheme ChessUI -destination 'platform=macOS' test

# List targets / schemes
xcodebuild -project ChessUI.xcodeproj -list
```

- Open in Xcode: `open ChessUI.xcodeproj` (or `xed .`).
- Run the built app: `open` the `ChessUI.app` under the DerivedData `Build/Products/Debug/`
  path printed by the build, or just Run (⌘R) in Xcode.
- Code signing: ad-hoc ("Sign to Run Locally"), CODE_SIGN_STYLE = Automatic,
  no team required. Hardened runtime auto-disabled under ad-hoc signing.
- Deployment target: macOS 14.0 (bumped from 13.0 for the two-parameter
  `onChange(of:initial:_:)` SwiftUI API). SWIFT_VERSION = 5.0.

## Conventions
- `Square(file:rank:)` is zero-based: file 0–7 = a–h, rank 0–7 = 1–8.
  a1 = (0,0) and is a dark square. Square is light when (file+rank) is odd.
- Model files (`Square.swift`, `Piece.swift`, `Position.swift`) live in the app
  target's folder; the test target ALSO compiles them (logic tests, no host). If
  any new model file is added, remember to add it to BOTH the app and test
  target Sources phases in the pbxproj.
- `Position.standard` is the starting position; `BoardView` defaults to it so the
  board is populated on launch.

## Chess piece art
- 12 SVGs (6 kinds × white/black) in `ChessUI/Assets.xcassets`, imageset names
  `wK,wQ,wR,wB,wN,wP,bK,...` (color letter + piece letter = `Piece.assetName`).
  Each imageset has `preserves-vector-representation: true`; Xcode's `actool`
  rasterizes them at build time (no runtime SVG parsing).
- Art is the **Cburnett** set from Wikimedia Commons (the Lichess/Wikipedia set),
  multi-licensed GFDL/BSD/GPLv2+. Attribution in `PIECES_CREDITS.md` (kept OUT of
  the .xcassets so actool doesn't warn). Sourced from
  `https://commons.wikimedia.org/wiki/Special:FilePath/Chess_{p}{l|d}t45.svg`
  (l=white, d=black), renamed to `wK.svg`…`bP.svg`; content unmodified.
- The original hand-drawn primitive-shape SVGs were replaced (user found them ugly).
- Render in SwiftUI with `Image(piece.assetName)`.

## Engine gotcha: always "stop" before re-analyzing
- A "go infinite" search never ends on its own, and a fresh "go" blocks until
  the previous search finishes. So `EngineSession.analyze` must ALWAYS send
  "stop" before `position`/`go` — do NOT gate it on an `analysing` flag, because
  the stale "bestmove" from the just-stopped search clears that flag before the
  next move, and skipping the stop deadlocks the engine ("Analysing…" forever
  with an empty/stale PV). Regression test: `EngineSessionTests` (real Stockfish).

## Shell gotcha (zsh)
- zsh does NOT word-split unquoted scalars, so `for x in $str` iterates ONCE over
  the whole string. Use an explicit array / index loop, or `${=str}`. (Bit me when
  downloading the piece SVGs in a loop.)

## Gotcha: stale app window when screenshotting
- `open <app>` brings an already-running instance to the front WITHOUT relaunching
  the new binary — a screenshot then shows the OLD UI (looked like an empty board).
  Use `killall ChessUI; open -n <app>` to force a fresh instance, then
  `screencapture -T 4 -o file.png`.

## Engine / UCI layer (step 2)
- `UCIProtocol.swift` — pure, testable parsers: `parseID`, `parseOption`
  (keyword-driven so names/values with spaces work), `parseInfo` (depth/score/
  pv...), `parseBestMove`. Types: `UCIOption`, `UCIOptionType`, `UCIInfo`
  (`scoreText(sideToMove:)` orients the eval to White).
- `UCIEngine.swift` — process driver. `validate(path:)` trims whitespace and
  checks exists/not-dir/executable (returns `LaunchError`). Launches via
  `Process`, streams stdout line-by-line on a private serial queue, writes
  commands to stdin. Ignores SIGPIPE so writing to a dead engine can't crash us.
- `EngineSession.swift` — `@MainActor ObservableObject`. Runs the handshake
  (uci → parse id/options → uciok → isready → readyok = ready), then
  `analyze(fen:sideToMove:)` sends `position fen` + `go infinite`; exposes
  name/author/options/latestInfo/bestMove/transcript.
- UI: `EngineConfigView` (sheet) = path field + Choose…(NSOpenPanel) + Connect +
  status + per-type option editors (check/spin/combo/string/button → setoption).
  `ContentView` = toolbar(Engine… + status) / board + Moves placeholder /
  AnalysisView. Auto-reconnects on launch to the persisted `@AppStorage("enginePath")`.
- A real Stockfish is installed at `/usr/local/bin/stockfish` (also lc0 at
  /opt/homebrew/bin/lc0). Tests: mock-engine shell script for the handshake, plus
  `testRealEngineAnalysisIfAvailable` (XCTSkip if no stockfish). 36 tests total.

## Rules engine + interaction (step 3)
- `Move.swift` — from/to/promotion, `.uci` string.
- `GameState.swift` — full state (flat `[Piece?]` indexed rank*8+file, side,
  `CastlingRights` OptionSet, enPassant, clocks). FEN parse + generate, attack
  detection, legal move generation (pins/castling/en passant/promotion handled),
  `make`, `isInCheck`, `isCheckmate`/`isStalemate`, and `perft`. Validated by
  perft vs known refs: startpos perft(4)=197281, Kiwipete perft(3)=97862,
  position-3 perft(4)=43238.
- `GameController.swift` — `@MainActor ObservableObject`. `attemptMove(from:to:
  promotion:)` returns `.made/.illegal/.needsPromotion`; history + `undo`,
  `reset`, `load(fen:)`, `statusText`, `checkedKingSquare`.
- `BoardView.swift` — rewritten: drag-and-drop AND tap-to-move, legal-target
  dots/rings, last-move + check highlights, and a promotion chooser overlay.
  Only side-to-move pieces are draggable; illegal drops snap back.
- `ContentView` wires it together: Undo / New Game buttons, status line, a real
  move list (UCI pairs), and `onChange(of: game.game)` re-sends FEN to the engine
  (`EngineSession.analyze` now sends `stop` before re-searching).
- GUI drag/tap can't be unit-tested headlessly (System Events needs a11y perms);
  the move/validation/undo/promotion logic is covered by tests instead. 52 tests.

## SAN + smarter analysis display (step 4)
- `SAN.swift` — `Move(uci:)` parser, and `GameState.san(for:)` (captures,
  disambiguation by file/rank, castling O-O/O-O-O, promotion `=Q`, en passant,
  `+`/`#` suffixes) plus `sanLine(forUCIMoves:)` to convert a whole engine PV.
- `EngineSession` now publishes `AnalysisLine` (depth, scoreText, pvSAN,
  start move number/side; `numberedPV` formats "1.d4 d5 2.c4 …"). Only `info`
  lines containing a separate `pv` token update it (parseInfo already treats
  `pv` and `multipv` as distinct tokens). The PV's UCI moves are converted to
  SAN against the analysed `GameState`.
- `AnalysisView` shows depth + score + the SAN PV (selectable). Raw transcript
  pane was dropped in favour of the structured line.
- Tested incl. converting the full 51-move example PV from CLAUDE.md. 63 tests.

## Status / steps (from CLAUDE.md)
1. Display the chess board. — DONE (board + labels + SVG pieces, start position).
2. Engine config dialog + validate path (file/executable) + start engine +
   UCI protocol + display analysis. — DONE.
3. Drag & drop pieces + legal-move validation + send updated position to
   engine. — DONE (tap-to-move also supported; promotion chooser; undo/new game).
4. Smarter analysis display: only pv-bearing info lines; show depth, score, and
   the PV converted to SAN. — DONE.
5. Moves pane displays moves in SAN. — DONE. GameController records `sanHistory`
   (SAN computed from the pre-move position as each move is played; popped on
   undo, cleared on reset/load); MovesView renders it as numbered W/B pairs.

## Open decisions
- SVG piece rendering: DECIDED — Cburnett SVG imagesets in the asset catalog.
- Full 3-pane layout (board / PGN moves / analysis) not yet built; step 1 shows
  the board only.
