import AppKit
import Foundation
import SwiftUI

@main
enum AtelierChessMain {
    static func main() {
        signal(SIGPIPE, SIG_IGN)
        let args = CommandLine.arguments
        if args.contains("--self-test") {
            Task { @MainActor in
                let code = await runSelfTests()
                exit(code)
            }
            RunLoop.main.run()
        } else if args.contains("--stress-test") {
            Task { @MainActor in
                let code = await StressTestRunner.runAll()
                exit(code)
            }
            RunLoop.main.run()
        } else if let idx = args.firstIndex(of: "--snapshot"), idx + 1 < args.count {
            let outDir = args[idx + 1]
            Task { @MainActor in
                await generateRetinaSnapshots(to: outDir)
                exit(0)
            }
            RunLoop.main.run()
        } else {
            MainActor.assumeIsolated {
                let app = NSApplication.shared
                let delegate = AppDelegate()
                app.delegate = delegate
                app.run()
            }
        }
    }

    @MainActor
    static func runSelfTests() async -> Int32 {
        var failures = 0
        func check(_ cond: Bool, _ label: String) {
            if !cond {
                fputs("FAIL: \(label)\n", stderr)
                failures += 1
            } else {
                print("PASS: \(label)")
            }
        }

        // 1. Castling, En Passant, Promotion, Checkmate, Stalemate
        if let castlePos = ChessPosition(fen: "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1"),
           let e1 = SquareCoord(algebraic: "e1") {
            let targets = castlePos.legalMoves(from: e1)
            check(targets.contains(where: { $0.isCastleKingside }) && targets.contains(where: { $0.isCastleQueenside }), "Castling both sides")
        } else { check(false, "Castling FEN load") }

        if let epPos = ChessPosition(fen: "rnbqkbnr/ppp1pppp/8/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 3"),
           let e5 = SquareCoord(algebraic: "e5") {
            check(epPos.legalMoves(from: e5).contains(where: { $0.isEnPassant }), "En Passant legal")
        } else { check(false, "En Passant FEN load") }

        if let promoPos = ChessPosition(fen: "8/4P3/8/8/8/8/k7/4K3 w - - 0 1"),
           let pm = promoPos.move(uci: "e7e8q") {
            let after = promoPos.applying(pm)
            check(after.piece(at: "e8")?.kind == .queen, "Pawn Promotion to Queen")
        } else { check(false, "Promotion") }

        var fools = ChessPosition()
        for san in ["f3", "e5", "g4", "Qh4"] {
            if let m = fools.move(san: san) { fools = fools.applying(m) }
        }
        check(fools.outcome == .checkmate(winner: .black), "Fool's Mate checkmate detection")

        if let stale = ChessPosition(fen: "7k/5Q2/6K1/8/8/8/8/8 b - - 0 1") {
            check(stale.outcome == .stalemate, "Stalemate detection")
        } else { check(false, "Stalemate FEN") }

        // 2. Verify all Lessons, Famous Games & Puzzles
        for lesson in ChessLibrary.lessons {
            for step in lesson.steps {
                guard let pos = ChessPosition(fen: step.fen) else { check(false, "Lesson FEN \(lesson.id)"); continue }
                for u in step.expectedMovesUci {
                    check(pos.move(uci: u) != nil, "Lesson move \(lesson.id) \(u)")
                }
            }
        }
        for game in ChessLibrary.famousGames {
            var p = ChessPosition()
            var ok = true
            for san in game.movesSan {
                guard let m = p.move(san: san) else { ok = false; break }
                p = p.applying(m)
            }
            check(ok, "Famous game \(game.id) (\(game.movesSan.count) plies)")
        }
        for pz in ChessLibrary.puzzles {
            guard var p = ChessPosition(fen: pz.fen) else { check(false, "Puzzle FEN \(pz.id)"); continue }
            var ok = true
            for u in pz.solutionUci {
                guard let m = p.move(uci: u) else { ok = false; break }
                p = p.applying(m)
            }
            if pz.motif.hasPrefix("mate-in-") {
                if case .checkmate = p.outcome {} else { ok = false }
            }
            check(ok, "Puzzle \(pz.id)")
        }

        // 3. Stockfish 19 Engine + Personalities + Coach Diagnostics
        let sfRes = await StockfishEngine.shared.computeAIMove(fen: "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1", personality: .strategist)
        check(!sfRes.uci.isEmpty && !sfRes.san.isEmpty, "Stockfish 19 reply to 1.e4 -> \(sfRes.san)")

        let before = ChessPosition(fen: "rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq - 1 2")!
        let after = ChessPosition(fen: "rnbqkbnr/pppp2pp/5p2/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 0 3")!
        let eBefore = await StockfishEngine.shared.analyzePosition(fen: before.fen, movetimeMs: 300, multiPV: 2)
        let eAfter = await StockfishEngine.shared.analyzePosition(fen: after.fen, movetimeMs: 300, multiPV: 2)
        let breakdown = CoachEngine.buildWeakMoveBreakdown(beforePos: before, afterPos: after, playedSan: "f6", beforeEngine: eBefore, afterEngine: eAfter, skillTier: .beginner)
        check(breakdown.whatWentWrong.contains("f6") && !breakdown.strongerAlternatives.isEmpty, "Coach 6-part weak-move breakdown")

        await StockfishEngine.shared.shutdown()
        return failures == 0 ? 0 : 1
    }

    @MainActor
    static func generateRetinaSnapshots(to dirPath: String) async {
        try? FileManager.default.createDirectory(atPath: dirPath, withIntermediateDirectories: true)
        ChessAppState.isSandbox = true
        let state = ChessAppState.shared

        func renderView(_ view: NSView, size: CGSize, file: String) {
            view.appearance = NSAppearance(named: .darkAqua)
            view.frame = CGRect(origin: .zero, size: size)
            view.layoutSubtreeIfNeeded()
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: dirPath).appendingPathComponent(file))
            }
        }

        state.isInspectorOpen = false
        state.showCoordinates = false
        state.boardEdition = .cyber
        state.screen = .hub
        renderView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 1080, height: 880), file: "hub.png")

        var pos1 = ChessPosition()
        for san in ["e4", "c5", "Nf3", "d6", "d4", "cxd4", "Nxd4", "Nf6", "Nc3", "a6"] {
            if let m = pos1.move(san: san) { pos1 = pos1.applying(m) }
        }
        state.position = pos1
        state.screen = .game
        state.session = .gauntlet(stage: 3)
        state.personality = .strategist
        state.timeControl = .rapid10
        state.clockWhiteSec = 547; state.clockBlackSec = 571
        state.combo = 3
        renderView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 1080, height: 880), file: "game_cyber.png")

        state.boardEdition = .bubblegum
        state.pieceSet = .holo
        renderView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 1080, height: 880), file: "game_bubblegum.png")

        state.boardEdition = .ice
        state.pieceSet = .chrome
        state.isInspectorOpen = true
        state.activeTab = .coach
        renderView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 1300, height: 880), file: "game_drawer.png")

        // Scripted play-test: real moves through the click API, engine grading, mate FX and result screen.
        func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
        func click(_ alg: String) { if let sq = SquareCoord(algebraic: alg) { state.selectOrMove(square: sq) } }
        state.isInspectorOpen = false
        state.boardEdition = .cyber
        state.startGauntlet(stage: 0)
        state.bossIntro = nil
        click("e2"); click("e4")
        print("playtest: after e4 history=\(state.history.map(\.san))")
        for _ in 0..<40 where state.history.count < 2 { await wait(0.25) }
        print("playtest: AI replied history=\(state.history.map(\.san)) toast=\(state.moveToast?.title ?? "-") combo=\(state.combo)")
        renderView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 1080, height: 880), file: "play_move.png")

        state.startGauntlet(stage: 0)
        state.bossIntro = nil
        state.loadStudyPosition(fen: "6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1")
        state.studyMode = false
        click("d1")
        print("playtest: legal targets from d1 = \(state.legalTargets.count)")
        renderView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 1080, height: 880), file: "play_select.png")
        click("d8")
        print("playtest: outcome=\(state.outcomeText ?? "none")")
        for _ in 0..<20 where state.matchResult == nil { await wait(0.2) }
        print("playtest: result=\(state.matchResult?.headline ?? "nil") xp=\(state.matchResult?.xpGained ?? -1) next=\(state.matchResult?.nextBoss?.shortName ?? "-") cleared=\(state.profile.gauntletCleared)")
        await wait(0.6)
        renderView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 1080, height: 880), file: "play_result.png")

        state.matchResult = nil
        state.startPuzzleRush()
        await wait(0.5)
        print("playtest: rush puzzle=\(state.currentRushPuzzle?.id ?? "nil") time=\(state.rush?.timeLeft ?? -1)")
        renderView(NSHostingView(rootView: MainStudioView(state: state)), size: CGSize(width: 1080, height: 880), file: "play_rush.png")
        await StockfishEngine.shared.shutdown()
    }
}
