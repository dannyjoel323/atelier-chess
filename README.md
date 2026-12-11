# Atelier Chess

A native macOS chess studio with a calm, gallery-style design. You look straight down at a physical board, with realistic overhead pieces on a warm cream canvas. It comes with the **Stockfish 19** engine and a personal chess coach that explains *why* a move is weak, not just that it is.

Built with Swift, AppKit, SwiftUI and CoreGraphics. It is not a web wrapper.

![Atelier Chess — Studio edition](docs/screenshots/board_clean.png)

## Download

**[Download the latest release →](https://github.com/dannyjoel323/atelier-chess/releases/latest)**

1. Download `Atelier-Chess-v1.0.0-macOS.zip` and unzip it.
2. Move `Atelier Chess.app` to your Applications folder.
3. The build is ad-hoc signed (not notarized), so the first time you open it, **right-click the app → Open**, then confirm.

Requirements: macOS 14 or later, plus [Node.js](https://nodejs.org) (`/usr/local/bin/node` or `/opt/homebrew/bin/node`), which runs the bundled Stockfish 19 WebAssembly engine. Without Node the app still works, but engine-backed features are unavailable.

## Features

**Play**
- Play against the AI, pass-and-play on one Mac, or start from a custom FEN position.
- Six AI personalities with different playing styles. Coach Elena (850), Tigran the Defender (1680), Mikhail the Aggressor (1750), Anatoly the Strategist (1850), Judit the Tactician (1950) and Magnus the Grandmaster (2850).
- Time controls: untimed, 1+0, 3+2, 5+0, 10+0 and 15+10.
- Undo/redo, flip board, resign, and automatic game saving with recovery on next launch.
- Every chess rule is enforced, including castling, en passant, promotion, check, checkmate, stalemate, threefold repetition and the 50-move rule. The move generator is Perft-verified.

**Look & feel**
- Four physical board editions: Studio Alabaster & Obsidian, Heritage Walnut & Boxwood, Artisanal Patina Wood, Carrara & Nero Stone.
- The board stays in the centre. A side drawer (`⌘K`) holds everything else.
- Legal-move dots, capture rings, last-move highlights, a lift-and-glide move animation, and optional coordinates and blindfold mode.

**Learn**
- Coach feedback on weak moves: what went wrong, why, the opponent's reply, stronger alternatives, the underlying principle, and how to recognise the pattern next time.
- Stockfish 19 evaluation, opening identification, interactive lessons, famous historical games, and 20 tactical and mate puzzles.
- Paste any PGN (or your current game) for a Stockfish-backed post-game review.

| Heritage Walnut & Boxwood | Side drawer |
| --- | --- |
| ![Heritage edition](docs/screenshots/board_wood.png) | ![Inspector drawer](docs/screenshots/board_inspector.png) |

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `⌘N` | New match |
| `⌘Z` / `⇧⌘Z` | Undo / redo move |
| `⌘F` | Flip board |
| `⌘K` | Toggle side drawer |
| `⌘L` | Toggle coordinates |
| `⌘B` | Toggle blindfold mode |
| `⌘1`–`⌘4` | Switch board edition |
| `⌘,` | Preferences |

## Build from source

Requires macOS 14+, Swift 6 (Xcode or Command Line Tools), and Node.js.

```bash
git clone https://github.com/dannyjoel323/atelier-chess.git
cd atelier-chess
bash scripts/bundle-app.sh          # builds and signs "Atelier Chess.app"
open "Atelier Chess.app"
```

### Tests

The app binary includes its own test runners:

```bash
"./Atelier Chess.app/Contents/MacOS/AtelierChess" --self-test    # rules, lessons, famous games, puzzles, engine, coach
"./Atelier Chess.app/Contents/MacOS/AtelierChess" --stress-test  # Perft, concurrent engine calls, fuzzing, PGN parsing, render timing
```

## Project layout

```
Sources/AtelierChess/
  App/       AppDelegate, menus, sound
  Chess/     Rules engine, Stockfish bridge, coach, opening book & library
  Store/     App state, clocks, undo/redo, autosave, profile
  UI/        Physical board renderer, main view, drawer, preferences
Vendor/stockfish/   Stockfish 19 (lite, single-threaded WASM build)
scripts/bundle-app.sh
```

## License

Atelier Chess is released under the [GNU GPL v3](LICENSE). It bundles [Stockfish](https://stockfishchess.org), which is also GPL v3 (see `Vendor/stockfish/COPYING.txt`).
