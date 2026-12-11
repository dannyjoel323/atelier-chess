import AppKit
import Foundation
import SwiftUI

enum StressTestRunner {
    @MainActor
    static func runAll() async -> Int32 {
        var failures = 0
        func assertCheck(_ condition: Bool, _ label: String) {
            if condition {
                print("STRESS PASS: \(label)")
            } else {
                fputs("STRESS FAIL: \(label)\n", stderr)
                failures += 1
            }
        }

        // MARK: - 1. Perft Move-Generator Torture Test (~341k nodes)
        let perftStart = Date()
        let startPos = ChessPosition()
        let sp1 = perft(startPos, depth: 1)
        let sp2 = perft(startPos, depth: 2)
        let sp3 = perft(startPos, depth: 3)
        let sp4 = perft(startPos, depth: 4)
        assertCheck(sp1 == 20 && sp2 == 400 && sp3 == 8902 && sp4 == 197281,
                    "Startpos Perft(1..4) = [\(sp1), \(sp2), \(sp3), \(sp4)] (expected 20, 400, 8902, 197281)")

        let kiwi = ChessPosition(fen: "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1")!
        let kw1 = perft(kiwi, depth: 1)
        let kw2 = perft(kiwi, depth: 2)
        let kw3 = perft(kiwi, depth: 3)
        assertCheck(kw1 == 48 && kw2 == 2039 && kw3 == 97862,
                    "Kiwipete Perft(1..3) = [\(kw1), \(kw2), \(kw3)] (expected 48, 2039, 97862)")

        let epPin = ChessPosition(fen: "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1")!
        let ep1 = perft(epPin, depth: 1)
        let ep2 = perft(epPin, depth: 2)
        let ep3 = perft(epPin, depth: 3)
        let ep4 = perft(epPin, depth: 4)
        assertCheck(ep1 == 14 && ep2 == 191 && ep3 == 2812 && ep4 == 43238,
                    "Horizontal EP-Pin Perft(1..4) = [\(ep1), \(ep2), \(ep3), \(ep4)] (expected 14, 191, 2812, 43238)")

        let totalNodes = sp1 + sp2 + sp3 + sp4 + kw1 + kw2 + kw3 + ep1 + ep2 + ep3 + ep4
        let perftSecs = max(0.001, Date().timeIntervalSince(perftStart))
        print(String(format: "METRIC: Perft processed %d nodes in %.2fs (%.0f nodes/sec)", totalNodes, perftSecs, Double(totalNodes) / perftSecs))

        // MARK: - 2. Concurrent Stockfish 19 Actor Bombardment (25 Simultaneous Tasks)
        let testFens: [String] = [
            "rnbqkbnr/pppppppp/8/8/8/8/PPPP1PPP/RNBQKBNR w KQkq - 0 1",
            "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1",
            "r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3",
            "r3k2r/pppq1ppp/2n5/3N4/8/8/PPP2PPP/R3K2R w KQkq - 0 1",
            "6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1",
            "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1", // Stalemate terminal
            "rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3", // Checkmate terminal
            "r2q1rk1/ppp2ppp/2n5/3p4/3P4/2PB1N2/PP3PPP/R2QR1K1 w - - 0 12",
            "2r3k1/5ppp/8/8/8/8/4QPPP/4R1K1 w - - 0 1",
            "5r1k/4N1pp/8/7Q/8/8/5PP1/2K1R3 w - - 0 1"
        ]

        let sfStart = Date()
        var sfMismatches = 0
        await withTaskGroup(of: (Int, String, Bool).self) { group in
            for idx in 0..<25 {
                let fen = testFens[idx % testFens.count]
                let pers = AIPersonalityID.allCases[idx % AIPersonalityID.allCases.count]
                group.addTask {
                    if idx % 2 == 0 {
                        let res = await StockfishEngine.shared.analyzePosition(fen: fen, movetimeMs: 120, multiPV: 3)
                        let pos = ChessPosition(fen: fen)!
                        let valid = pos.outcome.isOver ? res.bestMoveUci.isEmpty : (pos.move(uci: res.bestMoveUci) != nil)
                        return (idx, fen, valid && res.fen == fen)
                    } else {
                        let res = await StockfishEngine.shared.computeAIMove(fen: fen, personality: pers)
                        let pos = ChessPosition(fen: fen)!
                        let valid = pos.outcome.isOver ? res.uci.isEmpty : (pos.move(uci: res.uci) != nil)
                        return (idx, fen, valid)
                    }
                }
            }
            for await (idx, fen, ok) in group {
                if !ok {
                    fputs("CONCURRENCY FAIL: task \(idx) returned illegal/mismatched move for \(fen)\n", stderr)
                    sfMismatches += 1
                }
            }
        }
        assertCheck(sfMismatches == 0, String(format: "25 concurrent Stockfish 19 calls completed cleanly in %.2fs with 0 cross-talk errors", Date().timeIntervalSince(sfStart)))

        // MARK: - 3. Full AI-vs-AI Playout + Round-Trip + Repetition & 50-Move Rules
        var gamePos = ChessPosition()
        var playedSan: [String] = []
        var roundTripOk = true
        for ply in 0..<30 {
            if gamePos.outcome.isOver { break }
            let pers: AIPersonalityID = (ply % 2 == 0) ? .aggressor : .defender
            let ai = await StockfishEngine.shared.computeAIMove(fen: gamePos.fen, personality: pers)
            guard let m = gamePos.move(uci: ai.uci) else { roundTripOk = false; break }
            let san = gamePos.san(for: m)
            guard gamePos.move(san: san) == m else { roundTripOk = false; break }
            playedSan.append(san)
            gamePos = gamePos.applying(m)
            guard ChessPosition(fen: gamePos.fen)?.boardPlacementFEN == gamePos.boardPlacementFEN else {
                roundTripOk = false; break
            }
        }
        let exportedPGN = ChessPosition.formatPGN(movesSan: playedSan)
        let reparsed = ChessPosition.parsePGN(exportedPGN)
        assertCheck(roundTripOk && reparsed?.moves.count == playedSan.count && reparsed?.moves.last?.after.fen == gamePos.fen,
                    "30-ply AI-vs-AI playout + SAN/FEN/PGN round-trip integrity")

        // Threefold Repetition across Undo & Redo
        let state = ChessAppState.shared
        state.startNewGame(mode: .passAndPlay, color: .white, tc: .untimed)
        for mv in ["Nf3", "Nf6", "Ng1", "Ng8", "Nf3", "Nf6", "Ng1"] {
            _ = state.playSanOrUci(mv)
        }
        state.undoMove()
        state.redoMove()
        _ = state.playSanOrUci("Ng8")
        assertCheck(state.position.outcome == .threefoldRepetition, "Threefold repetition preserved across Undo/Redo")

        // 50-move rule check
        if let fiftyPos = ChessPosition(fen: "4k3/8/8/8/8/8/8/4K2R w - - 100 60") {
            assertCheck(fiftyPos.outcome == .fiftyMoveRule, "50-move rule detection at halfmoveClock=100")
        } else {
            assertCheck(false, "50-move FEN load")
        }

        // MARK: - 4. Rapid UI State & Clock Lifecycle Fuzzing (300 ops)
        state.startNewGame(mode: .passAndPlay, color: .white, tc: .blitz3)
        _ = state.playSanOrUci("e4")
        let firstTimerRunning = state.isClockRunning
        state.startNewGame(mode: .passAndPlay, color: .white, tc: .blitz3)
        _ = state.playSanOrUci("d4")
        let secondTimerRunning = state.isClockRunning
        assertCheck(firstTimerRunning && secondTimerRunning, "Clock timer restarts cleanly on second timed match")

        var fuzzOk = true
        for step in 0..<300 {
            switch step % 7 {
            case 0, 1, 2:
                if let m = state.position.legalMoves().randomElement() {
                    state.executeMove(m, animated: false)
                }
            case 3:
                state.undoMove()
            case 4:
                state.redoMove()
            case 5:
                state.startNewGame(mode: .passAndPlay, color: .white, tc: step % 2 == 0 ? .untimed : .blitz5)
            default:
                if let sq = SquareCoord(algebraic: "e2") {
                    _ = state.canPickUpPiece(at: sq)
                }
            }
            if state.position.findKing(.white) == nil || state.position.findKing(.black) == nil {
                fuzzOk = false
                break
            }
        }
        assertCheck(fuzzOk, "300-step randomized UI state & clock fuzzing completed with 0 invariant violations")

        // MARK: - 5. Torture PGN Parser Test
        let torturePGN = """
        [Event "Stress Open"]
        [Site "Atelier"]
        ; Opening comment line
        1. e4! {King's pawn} c5? (1... e5 2. Nf3 (2. Bc4 Nc6)) 2. Nf3 d6 3. d4 cxd4 4. Nxd4 Nf6 $1 5. Nc3 a6 6. Be3 e5 7. Nb3 Be6 8. f3 Be7 9. Qd2 0-0 10. 0-0-0? Nbd7 1-0
        """
        let parsedTorture = ChessPosition.parsePGN(torturePGN)
        let promoPGN = """
        [FEN "4k3/1P6/8/8/8/8/8/4K3 w - - 0 1"]
        ; Promotion without equals sign
        1. b8Q+ Ke7 2. Qe5+ *
        """
        let parsedPromo = ChessPosition.parsePGN(promoPGN)
        assertCheck((parsedTorture?.moves.count ?? 0) == 20 && parsedTorture?.moves[18].san == "O-O-O" && parsedPromo?.moves.first?.san == "b8=Q+",
                    "Torture PGN parser handled nested (...), {comments}, ; lines, $1 NAGs, 0-0-0, and b8Q+ (parsed \(parsedTorture?.moves.count ?? 0) + \(parsedPromo?.moves.count ?? 0) plies)")

        // MARK: - 6. Retina CoreGraphics Benchmark & Extreme Aspect Ratio Snapshots
        state.startNewGame(mode: .passAndPlay, color: .white, tc: .untimed)
        for san in ["e4", "c5", "Nf3", "d6", "d4", "cxd4", "Nxd4", "Nf6", "Nc3", "a6"] {
            _ = state.playSanOrUci(san)
        }
        let boardView = PhysicalBoardView(state: state)
        boardView.appearance = NSAppearance(named: .aqua)
        boardView.frame = CGRect(x: 0, y: 0, width: 920, height: 840)

        let drawStart = Date()
        for _ in 0..<60 {
            if let rep = boardView.bitmapImageRepForCachingDisplay(in: boardView.bounds) {
                boardView.cacheDisplay(in: boardView.bounds, to: rep)
            }
        }
        let avgFrameMs = (Date().timeIntervalSince(drawStart) / 60.0) * 1000.0
        print(String(format: "METRIC: PhysicalBoardView Retina render avg = %.2f ms/frame (60 frames)", avgFrameMs))
        assertCheck(avgFrameMs < 25.0, String(format: "CoreGraphics Retina render time %.2f ms/frame within interactive budget", avgFrameMs))

        // Capture extreme layout & En Passant snapshots
        let outDir = ProcessInfo.processInfo.environment["ATELIER_SNAPSHOT_DIR"]
            ?? URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("atelier-chess-stress-previews").path
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        func snapView(_ v: NSView, size: CGSize, name: String) {
            v.appearance = NSAppearance(named: .aqua)
            v.frame = CGRect(origin: .zero, size: size)
            v.layoutSubtreeIfNeeded()
            guard let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
            v.cacheDisplay(in: v.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: outDir).appendingPathComponent(name))
            }
        }

        // Compact 740x680 with Drawer Open
        state.isInspectorOpen = true
        state.activeTab = .match
        state.boardEdition = .studio
        snapView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 740, height: 680), name: "stress_compact_drawer.png")

        // Ultrawide 1440x820 Pure Gallery
        state.isInspectorOpen = false
        snapView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 1440, height: 820), name: "stress_ultrawide.png")

        // En Passant capture ring check
        state.loadStudyPosition(fen: "rnbqkbnr/ppp1pppp/8/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 3")
        if let e5 = SquareCoord(algebraic: "e5") {
            state.beginDragSelection(at: e5)
        }
        snapView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 920, height: 840), name: "stress_enpassant.png")

        await StockfishEngine.shared.shutdown()
        return failures == 0 ? 0 : 1
    }

    private static func perft(_ pos: ChessPosition, depth: Int) -> Int {
        if depth == 0 { return 1 }
        let moves = pos.legalMoves()
        if depth == 1 { return moves.count }
        var total = 0
        for m in moves {
            total += perft(pos.applying(m), depth: depth - 1)
        }
        return total
    }
}
