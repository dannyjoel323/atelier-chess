import Foundation

public struct OpeningInfo: Identifiable, Sendable {
    public var id: String { "\(eco)-\(name)-\(variation ?? "main")-\(moves.joined(separator: "_"))" }
    public let eco: String
    public let name: String
    public let variation: String?
    public let moves: [String]
    public let whitePlan: String
    public let blackPlan: String
    public let trapAlert: String?
    public let whiteWinPct: Int
    public let drawPct: Int
    public let blackWinPct: Int
}

public struct LessonStep: Sendable {
    public let instruction: String
    public let fen: String
    public let expectedMovesUci: [String]
    public let hint: String
    public let explanationOnSuccess: String
}

public struct CurriculumLesson: Identifiable, Sendable {
    public let id: String
    public let track: String
    public let title: String
    public let subtitle: String
    public let xpReward: Int
    public let steps: [LessonStep]
}

public struct FamousGame: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let players: String
    public let year: Int
    public let eco: String
    public let result: String
    public let description: String
    public let movesSan: [String]
    public let annotations: [Int: String]
}

public struct ChessPuzzle: Identifiable, Codable, Sendable {
    public let id: String
    public let title: String
    public let fen: String
    public let solutionUci: [String]
    public let motif: String
    public let rating: Int
    public let hint: String
    public let explanation: String
    public let isCustom: Bool
}

public enum ChessLibrary {
    public static let openings: [OpeningInfo] = [
        OpeningInfo(eco: "C50", name: "Italian Game", variation: nil, moves: ["e4", "e5", "Nf3", "Nc6", "Bc4"], whitePlan: "Target f7, build a center with c3+d4, and castle kingside.", blackPlan: "Play 3...Bc5 (Giuoco Piano) or 3...Nf6 (Two Knights).", trapAlert: nil, whiteWinPct: 37, drawPct: 34, blackWinPct: 29),
        OpeningInfo(eco: "C50", name: "Italian Game", variation: "Giuoco Piano", moves: ["e4", "e5", "Nf3", "Nc6", "Bc4", "Bc5"], whitePlan: "Build a classical pawn center with c3 and d4, castle kingside, and target f7.", blackPlan: "Control e5, castle safely, and counter with ...d6 and ...a6.", trapAlert: nil, whiteWinPct: 37, drawPct: 35, blackWinPct: 28),
        OpeningInfo(eco: "C57", name: "Italian Game", variation: "Two Knights Defense", moves: ["e4", "e5", "Nf3", "Nc6", "Bc4", "Nf6"], whitePlan: "Strike with Ng5 toward f7 or choose solid d3 + O-O.", blackPlan: "Meet 4.Ng5 with 4...d5! 5.exd5 Na5! for strong piece counterplay.", trapAlert: "Fried Liver Trap: 4.Ng5 d5 5.exd5 Nxd5?! 6.Nxf7! Kxf7 7.Qf3+ exposes Black's king.", whiteWinPct: 39, drawPct: 31, blackWinPct: 30),
        OpeningInfo(eco: "C60", name: "Ruy Lopez", variation: nil, moves: ["e4", "e5", "Nf3", "Nc6", "Bb5"], whitePlan: "Pressure e5 indirectly via c6, castle early, and prepare c3 + d4.", blackPlan: "Challenge the bishop with 3...a6 or play the Berlin 3...Nf6.", trapAlert: nil, whiteWinPct: 38, drawPct: 36, blackWinPct: 26),
        OpeningInfo(eco: "C70", name: "Ruy Lopez", variation: "Morphy Defense", moves: ["e4", "e5", "Nf3", "Nc6", "Bb5", "a6"], whitePlan: "Retreat 4.Ba4 keeping pressure on the diagonal, or trade 4.Bxc6.", blackPlan: "Develop 4...Nf6 and prepare ...b5 whenever needed.", trapAlert: nil, whiteWinPct: 38, drawPct: 37, blackWinPct: 25),
        OpeningInfo(eco: "C65", name: "Ruy Lopez", variation: "Berlin Defense", moves: ["e4", "e5", "Nf3", "Nc6", "Bb5", "Nf6"], whitePlan: "Castle with 4.O-O and contest the center with d4 or d3.", blackPlan: "Solidify e5, neutralize White's bishops, and enter a resilient endgame.", trapAlert: nil, whiteWinPct: 30, drawPct: 48, blackWinPct: 22),
        OpeningInfo(eco: "C42", name: "Petrov Defense", variation: "Classical", moves: ["e4", "e5", "Nf3", "Nf6"], whitePlan: "Capture 3.Nxe5 d6 4.Nf3 Nxe4 5.d4 for freer piece play.", blackPlan: "Mirror White's central control with ...d5 and ...Bd6.", trapAlert: "3.Nxe5 Nxe4?? loses to 4.Qe2!", whiteWinPct: 32, drawPct: 45, blackWinPct: 23),
        OpeningInfo(eco: "C44", name: "Scotch Game", variation: nil, moves: ["e4", "e5", "Nf3", "Nc6", "d4"], whitePlan: "Open central lines immediately for active minor pieces.", blackPlan: "Capture 3...exd4 and counterattack with ...Bc5 or ...Nf6.", trapAlert: nil, whiteWinPct: 38, drawPct: 34, blackWinPct: 28),
        OpeningInfo(eco: "B20", name: "Sicilian Defense", variation: nil, moves: ["e4", "c5"], whitePlan: "Play Nf3 and d4 to open the center and launch a kingside attack.", blackPlan: "Fight asymmetrically down the c-file with queenside expansion.", trapAlert: nil, whiteWinPct: 36, drawPct: 33, blackWinPct: 31),
        OpeningInfo(eco: "B90", name: "Sicilian Defense", variation: "Najdorf", moves: ["e4", "c5", "Nf3", "d6", "d4", "cxd4", "Nxd4", "Nf6", "Nc3", "a6"], whitePlan: "Play Be3, f3, Qd2, O-O-O (English Attack) or classical Be2.", blackPlan: "Control b5, expand with ...b5/...Bb7, and counterattack in the center.", trapAlert: nil, whiteWinPct: 37, drawPct: 34, blackWinPct: 29),
        OpeningInfo(eco: "B22", name: "Sicilian Defense", variation: "Alapin", moves: ["e4", "c5", "c3"], whitePlan: "Build a broad e4+d4 pawn center smoothly.", blackPlan: "Strike back immediately with 2...d5 or 2...Nf6.", trapAlert: nil, whiteWinPct: 36, drawPct: 35, blackWinPct: 29),
        OpeningInfo(eco: "C00", name: "French Defense", variation: nil, moves: ["e4", "e6"], whitePlan: "Seize space with d4/d5/e5 and press on the kingside.", blackPlan: "Attack the base of White's pawn chain with ...c5 and ...Nc6.", trapAlert: nil, whiteWinPct: 38, drawPct: 34, blackWinPct: 28),
        OpeningInfo(eco: "B12", name: "Caro-Kann Defense", variation: nil, moves: ["e4", "c6", "d4", "d5"], whitePlan: "Press space with 3.e5 or develop smoothly with 3.Nc3.", blackPlan: "Keep a rock-solid pawn structure and bring the c8 bishop out to f5.", trapAlert: nil, whiteWinPct: 36, drawPct: 36, blackWinPct: 28),
        OpeningInfo(eco: "B01", name: "Scandinavian Defense", variation: nil, moves: ["e4", "d5"], whitePlan: "Win tempos chasing Black's early queen with Nc3.", blackPlan: "Tuck the queen cleanly on a5 or d6 with a solid ...c6 pawn structure.", trapAlert: nil, whiteWinPct: 40, drawPct: 29, blackWinPct: 31),
        OpeningInfo(eco: "D06", name: "Queen's Gambit", variation: nil, moves: ["d4", "d5", "c4"], whitePlan: "Deflect Black's d5 center pawn to dominate e4 and c5.", blackPlan: "Hold d5 with ...e6 (QGD) or ...c6 (Slav).", trapAlert: nil, whiteWinPct: 39, drawPct: 37, blackWinPct: 24),
        OpeningInfo(eco: "D30", name: "Queen's Gambit Declined", variation: nil, moves: ["d4", "d5", "c4", "e6"], whitePlan: "Develop Nc3, Nf3, Bg5 and fight for c-file and central e4 breaks.", blackPlan: "Castle quickly and free the c8 bishop via ...c5 or ...b6.", trapAlert: nil, whiteWinPct: 38, drawPct: 39, blackWinPct: 23),
        OpeningInfo(eco: "D02", name: "London System", variation: nil, moves: ["d4", "d5", "Bf4"], whitePlan: "Construct a resilient d4-e3-c3 pyramid and control e5.", blackPlan: "Challenge the dark-squared bishop early with ...c5 and ...Bd6.", trapAlert: nil, whiteWinPct: 36, drawPct: 36, blackWinPct: 28),
        OpeningInfo(eco: "E60", name: "King's Indian Defense", variation: nil, moves: ["d4", "Nf6", "c4", "g6"], whitePlan: "Build an imposing e4+d4+c4 center and break on the queenside with c5.", blackPlan: "Fianchetto ...Bg7, castle, and launch a kingside pawn storm with ...e5/...f5.", trapAlert: nil, whiteWinPct: 39, drawPct: 33, blackWinPct: 28),
        OpeningInfo(eco: "E20", name: "Nimzo-Indian Defense", variation: nil, moves: ["d4", "Nf6", "c4", "e6", "Nc3", "Bb4"], whitePlan: "Claim the bishop pair and central space with e3/Qc2.", blackPlan: "Control e4 and target White's doubled c-pawns.", trapAlert: nil, whiteWinPct: 35, drawPct: 39, blackWinPct: 26),
        OpeningInfo(eco: "A10", name: "English Opening", variation: nil, moves: ["c4"], whitePlan: "Control d5 from the flank, often pairing with g3/Bg2.", blackPlan: "Contest the center with 1...e5 or 1...c5.", trapAlert: nil, whiteWinPct: 37, drawPct: 37, blackWinPct: 26),
    ]

    public static func detectOpening(movesSan: [String]) -> OpeningInfo? {
        guard !movesSan.isEmpty else { return nil }
        var best: OpeningInfo?
        var bestLen = 0
        for op in openings where op.moves.count <= movesSan.count {
            if Array(movesSan.prefix(op.moves.count)) == op.moves && op.moves.count >= bestLen {
                bestLen = op.moves.count
                best = op
            }
        }
        return best
    }

    public static func nextContinuations(movesSan: [String]) -> [(moveSan: String, opening: OpeningInfo)] {
        var seen = Set<String>()
        var out: [(String, OpeningInfo)] = []
        for op in openings where op.moves.count > movesSan.count {
            if Array(op.moves.prefix(movesSan.count)) == movesSan {
                let next = op.moves[movesSan.count]
                if seen.insert(next).inserted {
                    out.append((next, op))
                }
            }
        }
        return out
    }

    public static let lessons: [CurriculumLesson] = [
        CurriculumLesson(
            id: "lesson-pieces",
            track: "Foundations",
            title: "Piece Harmony & Center Control",
            subtitle: "Place knights and bishops where they radiate maximum central influence.",
            xpReward: 60,
            steps: [
                LessonStep(
                    instruction: "Develop a knight toward the center (c3 or f3) to control key central squares.",
                    fen: "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 1",
                    expectedMovesUci: ["b1c3", "g1f3"],
                    hint: "Click your knight on g1 or b1 and place it toward the center.",
                    explanationOnSuccess: "Developing knights toward the center (c3/f3) activates all 8 of their leaps."
                ),
                LessonStep(
                    instruction: "Develop your f1 bishop along the open diagonal to c4 (eyeing f7) or b5.",
                    fen: "r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3",
                    expectedMovesUci: ["f1c4", "f1b5"],
                    hint: "Move the f1 bishop to c4 (Italian) or b5 (Ruy Lopez).",
                    explanationOnSuccess: "Strong! Both c4 and b5 create immediate pressure on Black's camp."
                ),
            ]
        ),
        CurriculumLesson(
            id: "lesson-checkmate",
            track: "Foundations",
            title: "Check, Checkmate & Stalemate",
            subtitle: "Deliver clean checkmates without accidentally stalemating.",
            xpReward: 75,
            steps: [
                LessonStep(
                    instruction: "Black's king has no breathing room behind its f7, g7, h7 pawns. Deliver back-rank checkmate!",
                    fen: "6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1",
                    expectedMovesUci: ["d1d8"],
                    hint: "Slide your rook all the way to the 8th rank.",
                    explanationOnSuccess: "Rd8# is back-rank checkmate — always leave an escape square (luft) for your king."
                ),
                LessonStep(
                    instruction: "Deliver checkmate with your queen without stalemating Black's king on h8.",
                    fen: "7k/8/6K1/8/8/8/8/5Q2 w - - 0 1",
                    expectedMovesUci: ["f1f8", "f1a1", "f1g2"],
                    hint: "Avoid f1-f7 (which causes stalemate); check on f8 instead!",
                    explanationOnSuccess: "Qf8# wins cleanly! Always check that your opponent has legal moves if not in check."
                ),
            ]
        ),
        CurriculumLesson(
            id: "lesson-special",
            track: "Foundations",
            title: "Castling & En Passant",
            subtitle: "Master chess's essential special rules.",
            xpReward: 70,
            steps: [
                LessonStep(
                    instruction: "Castle kingside (O-O) to protect your king and activate your rook.",
                    fen: "r1bqk2r/pppp1ppp/2n2n2/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4",
                    expectedMovesUci: ["e1g1"],
                    hint: "Move your king from e1 to g1.",
                    explanationOnSuccess: "Castled! King safety and rook activation in a single tempo."
                ),
                LessonStep(
                    instruction: "Black just pushed ...d7-d5 past your e5 pawn. Capture en passant on d6!",
                    fen: "rnbqkbnr/ppp1pppp/8/3pP3/8/8/PPPP1PPP/RNBQKBNR w KQkq d6 0 3",
                    expectedMovesUci: ["e5d6"],
                    hint: "Move your e5 pawn diagonally onto d6.",
                    explanationOnSuccess: "En passant! Remember this special capture is only legal on the very next turn."
                ),
            ]
        ),
        CurriculumLesson(
            id: "lesson-forks",
            track: "Tactics",
            title: "Forks & Double Attacks",
            subtitle: "Attack two valuable targets at once so the defender can save only one.",
            xpReward: 95,
            steps: [
                LessonStep(
                    instruction: "Find the Royal Knight Fork checking Black's king and attacking the rook on a8!",
                    fen: "r3k2r/pppq1ppp/2n5/3N4/8/8/PPP2PPP/R3K2R w KQkq - 0 1",
                    expectedMovesUci: ["d5c7"],
                    hint: "Jump your d5 knight onto c7.",
                    explanationOnSuccess: "Nc7+ forks e8 and a8 simultaneously, winning a full rook."
                ),
            ]
        ),
        CurriculumLesson(
            id: "lesson-pins",
            track: "Tactics",
            title: "Pins & Skewers",
            subtitle: "Immobilize defenders along diagonals, files, and ranks.",
            xpReward: 95,
            steps: [
                LessonStep(
                    instruction: "Pin Black's c6 knight against their king with your bishop!",
                    fen: "r1bqk2r/pppp1ppp/2n2n2/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq - 2 3",
                    expectedMovesUci: ["f1b5"],
                    hint: "Move your f1 bishop to b5.",
                    explanationOnSuccess: "Bb5! The Spanish pin puts long-term pressure on Black's center."
                ),
                LessonStep(
                    instruction: "Skewer Black's queen (d6) against their rook (f8) along the a3–f8 diagonal!",
                    fen: "5r1k/8/3q4/8/8/8/1B6/6K1 w - - 0 1",
                    expectedMovesUci: ["b2a3"],
                    hint: "Slide your b2 bishop to a3.",
                    explanationOnSuccess: "Ba3! Skewering forces the queen to step aside and lose the rook behind it."
                ),
            ]
        ),
        CurriculumLesson(
            id: "lesson-discovered",
            track: "Tactics",
            title: "Discovered Check",
            subtitle: "Unmask a hidden battery with tempo.",
            xpReward: 110,
            steps: [
                LessonStep(
                    instruction: "Move your e5 knight to unleash a discovered check from Re1 while attacking the b7 queen!",
                    fen: "4k3/1q3ppp/8/4N3/8/8/5PPP/4R1K1 w - - 0 1",
                    expectedMovesUci: ["e5c6"],
                    hint: "Play Nc6+, checking with the rook and attacking b7 at once.",
                    explanationOnSuccess: "Nc6+! Discovered checks force the king to respond while the knight claims the queen."
                ),
            ]
        ),
        CurriculumLesson(
            id: "lesson-prophylaxis",
            track: "Strategy",
            title: "Outposts & Prophylaxis",
            subtitle: "Prevent your opponent's best plan and plant knights on permanent holes.",
            xpReward: 120,
            steps: [
                LessonStep(
                    instruction: "Black wants ...Bg4 to pin your knight. Play the quiet prophylactic pawn move h3 to stop it!",
                    fen: "r1bq1rk1/ppp1bppp/2np1n2/4p3/2B1P3/2NP1N2/PPP2PPP/R1BQ1RK1 w - - 0 7",
                    expectedMovesUci: ["h2h3"],
                    hint: "Push h2-h3 to take away g4.",
                    explanationOnSuccess: "h3 is textbook prophylaxis — stopping your opponent's idea before executing your own."
                ),
            ]
        ),
        CurriculumLesson(
            id: "lesson-opposition",
            track: "Endgames",
            title: "King & Pawn Opposition",
            subtitle: "Outflank the enemy king to escort a lone pawn to promotion.",
            xpReward: 125,
            steps: [
                LessonStep(
                    instruction: "Step directly in front of your pawn and seize opposition!",
                    fen: "4k3/8/8/4P3/4K3/8/8/8 w - - 0 1",
                    expectedMovesUci: ["e4d5", "e4f5"],
                    hint: "Move your king to d5 or f5 — never push e6 yet.",
                    explanationOnSuccess: "King in front of the pawn! Seizing opposition guarantees promotion."
                ),
            ]
        ),
    ]

    public static let famousGames: [FamousGame] = [
        FamousGame(
            id: "opera-1858",
            title: "The Opera Game",
            players: "Paul Morphy vs. Duke Karl & Count Isouard",
            year: 1858,
            eco: "C41",
            result: "1-0",
            description: "The purest textbook demonstration of rapid development and sacrificing material to keep a king uncastled.",
            movesSan: [
                "e4", "e5", "Nf3", "d6", "d4", "Bg4", "dxe5", "Bxf3", "Qxf3", "dxe5",
                "Bc4", "Nf6", "Qb3", "Qe7", "Nc3", "c6", "Bg5", "b5", "Nxb5", "cxb5",
                "Bxb5+", "Nbd7", "O-O-O", "Rd8", "Rxd7", "Rxd7", "Rd1", "Qe6", "Bxd7+", "Nxd7",
                "Qb8+", "Nxb8", "Rd8#"
            ],
            annotations: [
                19: "Morphy sacrifices a knight (Nxb5!) to tear open lines against Black's uncastled king.",
                25: "Rxd7! sacrifices the exchange so the final rook enters d1 with decisive tempo.",
                31: "Qb8+!! Morphy's immortal Queen sacrifice deflecting the last defender of d8."
            ]
        ),
        FamousGame(
            id: "immortal-1851",
            title: "The Immortal Game",
            players: "Adolf Anderssen vs. Lionel Kieseritzky",
            year: 1851,
            eco: "C33",
            result: "1-0",
            description: "Anderssen sacrifices a bishop, both rooks, and his queen to weave a three-minor-piece checkmate.",
            movesSan: [
                "e4", "e5", "f4", "exf4", "Bc4", "Qh4+", "Kf1", "b5", "Bxb5", "Nf6",
                "Nf3", "Qh6", "d3", "Nh5", "Nh4", "Qg5", "Nf5", "c6", "g4", "Nf6",
                "Rg1", "cxb5", "h4", "Qg6", "h5", "Qg5", "Qf3", "Ng8", "Bxf4", "Qf6",
                "Nc3", "Bc5", "Nd5", "Qxb2", "Bd6", "Bxg1", "e5", "Qxa1+", "Ke2", "Na6",
                "Nxg7+", "Kd8", "Qf6+", "Nxf6", "Be7#"
            ],
            annotations: [
                35: "Bd6! leaves both rooks hanging because Black's queen is cut off from defending.",
                43: "Qf6+! forces Nxf6 so the bishop delivers checkmate on e7."
            ]
        ),
        FamousGame(
            id: "century-1956",
            title: "The Game of the Century",
            players: "Donald Byrne vs. Bobby Fischer (Age 13)",
            year: 1956,
            eco: "D92",
            result: "0-1",
            description: "Thirteen-year-old Bobby Fischer sacrifices his Queen on move 17 for an irresistible windmill combination.",
            movesSan: [
                "Nf3", "Nf6", "c4", "g6", "Nc3", "Bg7", "d4", "O-O", "Bf4", "d5",
                "Qb3", "dxc4", "Qxc4", "c6", "e4", "Nbd7", "Rd1", "Nb6", "Qc5", "Bg4",
                "Bg5", "Na4", "Qa3", "Nxc3", "bxc3", "Nxe4", "Bxe7", "Qb6", "Bc4", "Nxc3",
                "Bc5", "Rfe8+", "Kf1", "Be6", "Bxb6", "Bxc4+", "Kg1", "Ne2+", "Kf1", "Nxd4+",
                "Kg1", "Ne2+", "Kf1", "Nc3+", "Kg1", "axb6", "Qb4", "Ra4", "Qxb6", "Nxd1",
                "h3", "Rxa2", "Kh2", "Nxf2", "Re1", "Rxe1", "Qd8+", "Bf8", "Nxe1", "Bd5",
                "Nf3", "Ne4", "Qb8", "b5", "h4", "h5", "Ne5", "Kg7", "Kg1", "Bc5+",
                "Kf1", "Ng3+", "Ke1", "Bb4+", "Kd1", "Bb3+", "Kc1", "Ne2+", "Kb1", "Nc3+",
                "Kc1", "Rc2#"
            ],
            annotations: [
                22: "11...Na4! ignores the rook/center and strikes c3 with furious initiative.",
                34: "17...Be6!! leaves the Queen on b6 en prise to unleash the iconic bishop+knight windmill."
            ]
        ),
        FamousGame(
            id: "kasparov-1999",
            title: "Kasparov's Immortal",
            players: "Garry Kasparov vs. Veselin Topalov",
            year: 1999,
            eco: "B07",
            result: "1-0",
            description: "Kasparov calculates a 15-move king-hunt combination beginning with 24.Rxd4!!",
            movesSan: [
                "e4", "d6", "d4", "Nf6", "Nc3", "g6", "Be3", "Bg7", "Qd2", "c6",
                "f3", "b5", "Nge2", "Nbd7", "Bh6", "Bxh6", "Qxh6", "Bb7", "a3", "e5",
                "O-O-O", "Qe7", "Kb1", "a6", "Nc1", "O-O-O", "Nb3", "exd4", "Rxd4", "c5",
                "Rd1", "Nb6", "g3", "Kb8", "Na5", "Ba8", "Bh3", "d5", "Qf4+", "Ka7",
                "Rhe1", "d4", "Nd5", "Nbxd5", "exd5", "Qd6", "Rxd4", "cxd4", "Re7+", "Kb6",
                "Qxd4+", "Kxa5", "b4+", "Ka4", "Qc3", "Qxd5", "Ra7", "Bb7", "Rxb7", "Qc4",
                "Qxf6", "Kxa3", "Qxa6+", "Kxb4", "c3+", "Kxc3", "Qa1+", "Kd2", "Qb2+", "Kd1",
                "Bf1", "Rd2", "Rd7", "Rxd7", "Bxc4", "bxc4", "Qxh8", "Rd3", "Qa8", "c3",
                "Qa4+", "Ke1", "f4", "f5", "Kc1", "Rd2", "Qa7"
            ],
            annotations: [
                47: "24.Rxd4!! sacrifices a full rook to drag Topalov's king across the entire board.",
                49: "25.Re7+! forces the king onto the exposed queenside."
            ]
        ),
    ]

    public static let puzzles: [ChessPuzzle] = [
        ChessPuzzle(id: "pz-m1-backrank", title: "Back-Rank Verdict", fen: "6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1", solutionUci: ["d1d8"], motif: "mate-in-1", rating: 720, hint: "Black's king is sealed on the 8th rank by its f7, g7, h7 pawns.", explanation: "1.Rd8# delivers an immediate back-rank checkmate.", isCustom: false),
        ChessPuzzle(id: "pz-m1-smothered", title: "Smothered Crown", fen: "6rk/6pp/8/6N1/8/8/6PP/6K1 w - - 0 1", solutionUci: ["g5f7"], motif: "mate-in-1", rating: 820, hint: "Black's rook on g8 and pawns on g7/h7 box the king in completely.", explanation: "1.Nf7# is a classic smothered checkmate.", isCustom: false),
        ChessPuzzle(id: "pz-m1-arabian", title: "Arabian Corner Mate", fen: "7k/8/5NK1/8/8/8/8/5R2 w - - 0 1", solutionUci: ["f1h1"], motif: "mate-in-1", rating: 880, hint: "Your knight on f6 and king on g6 take away g8 and h7. Swing the rook to the h-file.", explanation: "1.Rh1# is checkmate along the open h-file.", isCustom: false),
        ChessPuzzle(id: "pz-m1-lolli", title: "Lolli's Corner Mate", fen: "5rk1/5p1p/5PpQ/8/8/8/6PP/6K1 w - - 0 1", solutionUci: ["h6g7"], motif: "mate-in-1", rating: 800, hint: "Your f6 pawn supports g7 and blocks f7.", explanation: "1.Qg7# is Lolli's checkmate pattern.", isCustom: false),
        ChessPuzzle(id: "pz-m1-battery", title: "Long-Diagonal Battery", fen: "5rk1/5p1p/6p1/8/3Q4/2B5/6PP/6K1 w - - 0 1", solutionUci: ["d4g7"], motif: "mate-in-1", rating: 840, hint: "Your Queen and Bishop both focus on g7.", explanation: "1.Qg7# wins immediately.", isCustom: false),
        ChessPuzzle(id: "pz-m2-opera", title: "Morphy's Opera Sacrifice", fen: "3rkb1r/p2n1ppp/4q3/4p1B1/4P3/1Q6/PPP2PPP/2KR4 w k - 0 15", solutionUci: ["b3b8", "d7b8", "d1d8"], motif: "mate-in-2", rating: 1280, hint: "Sacrifice your Queen on b8 to deflect the defender of d8.", explanation: "1.Qb8+! Nxb8 2.Rd8# — Morphy's Opera finale.", isCustom: false),
        ChessPuzzle(id: "pz-m2-deflection", title: "Back-Rank Deflection", fen: "2r3k1/5ppp/8/8/8/8/4QPPP/4R1K1 w - - 0 1", solutionUci: ["e2e8", "c8e8", "e1e8"], motif: "mate-in-2", rating: 1140, hint: "Sacrifice your Queen on e8 to deflect Black's c8 rook.", explanation: "1.Qe8+! Rxe8 2.Rxe8#.", isCustom: false),
        ChessPuzzle(id: "pz-m2-philidor", title: "Philidor's Legacy", fen: "5r1k/6pp/7N/3Q4/8/8/6PP/6K1 w - - 0 1", solutionUci: ["d5g8", "f8g8", "h6f7"], motif: "mate-in-2", rating: 1380, hint: "Sacrifice your Queen on g8 (guarded by h6) to force Rxg8.", explanation: "1.Qg8+! Rxg8 2.Nf7# smothered mate!", isCustom: false),
        ChessPuzzle(id: "pz-m2-anastasia", title: "Anastasia's Mate", fen: "5r1k/4N1pp/8/7Q/8/8/5PP1/2K1R3 w - - 0 1", solutionUci: ["h5h7", "h8h7", "e1h1"], motif: "mate-in-2", rating: 1420, hint: "Sacrifice the Queen on h7 to drag Black's king onto the open h-file.", explanation: "1.Qxh7+! Kxh7 2.Rh1# is Anastasia's Mate.", isCustom: false),
        ChessPuzzle(id: "pz-m3-legacy", title: "Philidor's Full Wind-Up", fen: "5rk1/5Npp/8/3Q4/8/8/6PP/6K1 w - - 0 1", solutionUci: ["f7h6", "g8h8", "d5g8", "f8g8", "h6f7"], motif: "mate-in-3", rating: 1620, hint: "Deliver double check on h6 first, then sacrifice the Queen on g8!", explanation: "1.Nh6++ Kh8 2.Qg8+ Rxg8 3.Nf7#.", isCustom: false),
        ChessPuzzle(id: "pz-fork-royal", title: "Royal Knight Fork", fen: "r3k2r/pppq1ppp/2n5/3N4/8/8/PPP2PPP/R3K2R w KQkq - 0 1", solutionUci: ["d5c7"], motif: "fork", rating: 950, hint: "Check the king and attack the corner rook in a single jump.", explanation: "1.Nc7+ forks King and Rook.", isCustom: false),
        ChessPuzzle(id: "pz-fork-f7", title: "Family Fork on f7", fen: "r1bqk2r/pppp1ppp/2n2n2/2b1N3/2B1P3/8/PPPP1PPP/RNBQK2R w KQkq - 0 5", solutionUci: ["e5f7"], motif: "fork", rating: 1120, hint: "Leap onto f7 to hit Queen and Rook while your bishop protects the knight.", explanation: "1.Nxf7 forks d8 and h8 safely.", isCustom: false),
        ChessPuzzle(id: "pz-fork-pawn", title: "Center Pawn Fork", fen: "r1bqk2r/ppp2ppp/2n5/2b1n3/4P3/2N2N2/PPPP1PPP/R1BQKB1R w KQkq - 0 6", solutionUci: ["d2d4"], motif: "fork", rating: 1020, hint: "Push a central pawn attacking two minor pieces at once.", explanation: "1.d4! forks the c5 bishop and e5 knight.", isCustom: false),
        ChessPuzzle(id: "pz-fork-queen", title: "Queen Diagonal-Rank Fork", fen: "4k3/pp3ppp/8/8/2b5/8/PP3PPP/3Q2K1 w - - 0 1", solutionUci: ["d1a4"], motif: "fork", rating: 1080, hint: "Check the king along a4–e8 while attacking the loose c4 bishop.", explanation: "1.Qa4+ wins the undefended bishop.", isCustom: false),
        ChessPuzzle(id: "pz-pin-c6", title: "Exploiting the Pin", fen: "r2qk2r/ppp2ppp/2n2n2/1B1pb1B1/4P3/2N2N2/PPP2PPP/R2Q1RK1 w kq - 0 8", solutionUci: ["f3e5"], motif: "pin", rating: 1200, hint: "Black's c6 knight is pinned to e8 and cannot defend e5.", explanation: "1.Nxe5! wins the bishop cleanly.", isCustom: false),
        ChessPuzzle(id: "pz-skewer-royal", title: "Royal Skewer", fen: "8/8/4q3/8/4k3/8/8/2R3K1 w - - 0 1", solutionUci: ["c1e1"], motif: "skewer", rating: 1120, hint: "Check the king along the e-file directly in front of the queen.", explanation: "1.Re1+! skewers King and Queen.", isCustom: false),
        ChessPuzzle(id: "pz-skewer-bishop", title: "Diagonal Skewer", fen: "5r1k/8/3q4/8/8/8/1B6/6K1 w - - 0 1", solutionUci: ["b2a3"], motif: "skewer", rating: 1180, hint: "Slide your bishop onto the a3–f8 diagonal.", explanation: "1.Ba3! skewers the queen against the f8 rook.", isCustom: false),
        ChessPuzzle(id: "pz-disc-royal", title: "Discovered Check Windfall", fen: "4k3/1q3ppp/8/4N3/8/8/5PPP/4R1K1 w - - 0 1", solutionUci: ["e5c6"], motif: "discovered-attack", rating: 1260, hint: "Move the e5 knight to reveal rook check and attack the b7 queen.", explanation: "1.Nc6+! wins the queen via discovered check.", isCustom: false),
        ChessPuzzle(id: "pz-greek-gift", title: "Greek Gift Sacrifice", fen: "r2q1rk1/ppp2ppp/2n5/3p4/3P4/2PB1N2/PP3PPP/R2QR1K1 w - - 0 12", solutionUci: ["d3h7"], motif: "sacrifice", rating: 1450, hint: "Crack open the h7 pawn with your bishop.", explanation: "1.Bxh7+! Kxh7 2.Ng5+ launches a decisive kingside attack.", isCustom: false),
        ChessPuzzle(id: "pz-endgame-opp", title: "Winning Pawn Opposition", fen: "4k3/8/8/4P3/4K3/8/8/8 w - - 0 1", solutionUci: ["e4d5"], motif: "endgame", rating: 1180, hint: "Step in front of your pawn to seize opposition.", explanation: "1.Kd5 guarantees promotion.", isCustom: false),
    ]
}
