# Atelier Chess

A native macOS chess arcade in full **Y2K / Millennium** style: neon grid horizons, liquid-chrome type, glossy jelly buttons and a set of **Blender-rendered** pieces (iridescent pearl chrome vs. grape candy acrylic, or ice jelly vs. black holo chrome). It comes with the **Stockfish 19** engine, a boss-rush Gauntlet, Puzzle Rush, live move-quality combos, XP levels with unlockable themes, and a personal coach that explains *why* a move is weak.

Built with Swift, AppKit, SwiftUI and CoreGraphics. It is not a web wrapper.

![Atelier Chess — Millennium hub](docs/screenshots/hub.png)

![Gauntlet game](docs/screenshots/game_cyber.png)

## Download

**[Download the latest release →](https://github.com/dannyjoel323/atelier-chess/releases/latest)**

1. Download `Atelier-Chess-v1.0.0-macOS.zip` and unzip it.
2. Move `Atelier Chess.app` to your Applications folder.
3. The build is ad-hoc signed (not notarized), so the first time you open it, **right-click the app → Open**, then confirm.

Requirements: macOS 14 or later, plus [Node.js](https://nodejs.org) (`/usr/local/bin/node` or `/opt/homebrew/bin/node`), which runs the bundled Stockfish 19 WebAssembly engine. Without Node the app still works, but engine-backed features are unavailable.

## What's new in 2.0 — Millennium Edition

- **Arcade hub**: player card with level, rank, ELO and XP bar; mode tiles; Gauntlet ladder; style locker; achievements.
- **Gauntlet**: beat six AI bosses in a row (Elena → Tigran → Mikhail → Anatoly → Judit → Magnus), each with a boss intro, taunts and a defeat line.
- **Puzzle Rush**: 3:00 on the clock, 3 strikes, best score saved.
- **Live move grading**: Stockfish grades each of your moves (BEST MOVE, EXCELLENT, BLUNDER!!) and chains good moves into **COMBO ×N** for bonus XP.
- **Progression**: XP levels unlock board themes (Cyber Grid, Bubblegum Pop, Chrome Ice, Acid Rave, Classic Studio) and the Holo piece set; 8 achievements.
- **Juice**: sparkle bursts on captures, board shake on checks, confetti on mate, synth sound kit, and an arcade music loop.
- **Game HUD**: player and boss cards with clocks, captured pieces and material count, plus a holographic eval bar.

### Regenerating the 3D pieces

The pieces are modelled procedurally in Blender (lathe profiles, a sculpted bezier knight, boolean crenels) and rendered with Cycles:

```bash
bash scripts/blender/render_all.sh     # writes Assets/Pieces/<set>/<color><kind>.png + manifest.json
```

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

| Bubblegum Pop + Holo pieces | Side drawer |
| --- | --- |
| ![Bubblegum](docs/screenshots/game_bubblegum.png) | ![Drawer](docs/screenshots/game_drawer.png) |

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| `⇧⌘H` | Arcade hub |
| `⌘N` | Rematch / new match |
| `⌘G` | Gauntlet |
| `⌘R` | Puzzle Rush |
| `⌘Z` / `⇧⌘Z` | Undo / redo move |
| `⌘F` | Flip board |
| `⌘K` | Toggle side drawer |
| `⌘L` | Toggle coordinates |
| `⌘B` | Toggle blindfold mode |
| `⌘1`–`⌘5` | Switch board theme (if unlocked) |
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
