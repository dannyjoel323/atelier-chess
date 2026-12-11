import Foundation

public enum TacticalMotif: String, Codable, CaseIterable, Sendable {
    case hangingPiece = "hanging-piece"
    case fork = "fork"
    case pin = "pin"
    case skewer = "skewer"
    case discoveredAttack = "discovered-attack"
    case backRank = "back-rank"
    case mateThreat = "mate-threat"
    case sacrifice = "sacrifice"
    case kingSafety = "king-safety"
    case pawnStructure = "pawn-structure"
    case endgameTechnique = "endgame-technique"
    case openingPrinciple = "opening-principle"

    public var displayTitle: String {
        rawValue.replacingOccurrences(of: "-", with: " ").capitalized
    }
}

public enum MoveClassification: String, Codable, Sendable {
    case brilliant, best, excellent, good, book, inaccuracy, mistake, blunder
}

public struct MotifFinding: Sendable {
    public let motif: TacticalMotif
    public let side: PieceColor
    public let squares: [SquareCoord]
    public let summary: String
    public let isCritical: Bool
}

public struct EngineLine: Sendable {
    public let multiPV: Int
    public let depth: Int
    public let cpWhite: Int
    public let mateWhite: Int?
    public let winProbWhite: Double
    public let pvUci: [String]
    public let pvSan: [String]
    public var bestMoveUci: String { pvUci.first ?? "" }
    public var bestMoveSan: String { pvSan.first ?? "" }
}

public struct EngineAnalysis: Sendable {
    public let fen: String
    public let depth: Int
    public let bestMoveUci: String
    public let bestMoveSan: String
    public let cpWhite: Int
    public let mateWhite: Int?
    public let winProbWhite: Double
    public let lines: [EngineLine]
}

public struct PositionReport: Sendable {
    public let phase: String // opening | middlegame | endgame
    public let materialBalanceWhite: Int
    public let centerControl: (white: Int, black: Int)
    public let development: (white: Int, black: Int)
    public let whiteKingStatus: String
    public let blackKingStatus: String
    public let whiteCastled: Bool
    public let blackCastled: Bool
    public let pawnStructures: [String]
    public let motifs: [MotifFinding]
    public let opponentThreats: [String]
}

public enum PositionAnalyzer {
    public static func classifyMove(winProbLoss: Double, isBest: Bool) -> MoveClassification {
        if isBest || winProbLoss <= 1.5 { return .best }
        if winProbLoss <= 4.5 { return .excellent }
        if winProbLoss <= 9.0 { return .good }
        if winProbLoss <= 16.0 { return .inaccuracy }
        if winProbLoss <= 28.0 { return .mistake }
        return .blunder
    }

    public static func detectPhase(_ pos: ChessPosition) -> String {
        var nonPawn = 0
        var queens = 0
        for p in pos.squares.compactMap({ $0 }) where p.kind != .king && p.kind != .pawn {
            nonPawn += p.kind.pointValue
            if p.kind == .queen { queens += 1 }
        }
        if pos.fullmoveNumber <= 10 && nonPawn >= 46 { return "opening" }
        if nonPawn <= 22 || (queens == 0 && nonPawn <= 30) { return "endgame" }
        return "middlegame"
    }

    public static func analyze(_ pos: ChessPosition, engine: EngineAnalysis? = nil) -> PositionReport {
        let phase = detectPhase(pos)
        let mat = pos.materialAndCaptures()

        var whiteCenter = 0
        var blackCenter = 0
        for alg in ["d4", "e4", "d5", "e5"] {
            if let sq = SquareCoord(algebraic: alg) {
                if pos.isSquareAttacked(sq, by: .white) { whiteCenter += 2 }
                if pos.isSquareAttacked(sq, by: .black) { blackCenter += 2 }
                if pos.piece(at: sq)?.color == .white { whiteCenter += 1 }
                if pos.piece(at: sq)?.color == .black { blackCenter += 1 }
            }
        }

        let whiteDev = countDeveloped(pos, color: .white)
        let blackDev = countDeveloped(pos, color: .black)

        let wk = pos.findKing(.white)
        let bk = pos.findKing(.black)
        let wCastled = wk?.algebraic == "g1" || wk?.algebraic == "c1"
        let bCastled = bk?.algebraic == "g8" || bk?.algebraic == "c8"

        let wStatus = kingSafetyText(pos, color: .white, kingSq: wk, castled: wCastled, phase: phase)
        let bStatus = kingSafetyText(pos, color: .black, kingSq: bk, castled: bCastled, phase: phase)

        var motifs: [MotifFinding] = []
        motifs.append(contentsOf: detectHangingPieces(pos))
        motifs.append(contentsOf: detectForks(pos))
        motifs.append(contentsOf: detectPinsAndSkewers(pos))
        motifs.append(contentsOf: detectBackRank(pos))

        var threats: [String] = []
        if pos.isInCheck() {
            threats.append("\(pos.turn.displayName) is currently in check.")
        }
        if let mate = engine?.mateWhite {
            threats.append("Forced checkmate in \(abs(mate)) move(s) for \(mate > 0 ? "White" : "Black").")
        }
        if let pv = engine?.lines.first?.pvSan, !pv.isEmpty {
            threats.append("Top engine line: \(pv.prefix(4).joined(separator: " "))")
        }

        return PositionReport(
            phase: phase,
            materialBalanceWhite: mat.whiteScore - mat.blackScore,
            centerControl: (whiteCenter, blackCenter),
            development: (whiteDev, blackDev),
            whiteKingStatus: wStatus,
            blackKingStatus: bStatus,
            whiteCastled: wCastled,
            blackCastled: bCastled,
            pawnStructures: analyzePawnStructures(pos),
            motifs: motifs,
            opponentThreats: threats
        )
    }

    private static func countDeveloped(_ pos: ChessPosition, color: PieceColor) -> Int {
        let rank = color == .white ? 0 : 7
        var undeveloped = 0
        for file in [1, 2, 5, 6] {
            if let sq = SquareCoord(file: file, rank: rank),
               let p = pos.piece(at: sq),
               p.color == color && (p.kind == .knight || p.kind == .bishop) {
                undeveloped += 1
            }
        }
        return 4 - undeveloped
    }

    private static func kingSafetyText(_ pos: ChessPosition, color: PieceColor, kingSq: SquareCoord?, castled: Bool, phase: String) -> String {
        guard let sq = kingSq else { return "Unknown" }
        if phase == "endgame" { return "Active endgame king on \(sq.algebraic)" }
        if castled {
            let shieldRank = color == .white ? 1 : 6
            var shield = 0
            for df in -1...1 {
                if let pSq = SquareCoord(file: sq.file + df, rank: shieldRank),
                   let p = pos.piece(at: pSq), p.color == color, p.kind == .pawn {
                    shield += 1
                }
            }
            if shield >= 3 { return "Safely castled on \(sq.algebraic) with intact pawn shield" }
            return "Castled on \(sq.algebraic) with slightly loosened pawn cover"
        }
        if sq.file == 3 || sq.file == 4 {
            return "Uncastled in center (\(sq.algebraic))"
        }
        return "King on \(sq.algebraic)"
    }

    private static func analyzePawnStructures(_ pos: ChessPosition) -> [String] {
        var tags: [String] = []
        for color in PieceColor.allCases {
            var fileCounts = Array(repeating: 0, count: 8)
            var pawns: [SquareCoord] = []
            var oppPawns: [SquareCoord] = []
            for idx in 0..<64 {
                guard let p = pos.squares[idx], let sq = SquareCoord.fromIndex(idx), p.kind == .pawn else { continue }
                if p.color == color {
                    fileCounts[sq.file] += 1
                    pawns.append(sq)
                } else {
                    oppPawns.append(sq)
                }
            }
            let doubled = fileCounts.enumerated().compactMap { $0.element >= 2 ? String(Character(UnicodeScalar(97 + $0.offset)!)) : nil }
            if !doubled.isEmpty {
                tags.append("\(color.displayName) has doubled pawns on the \(doubled.joined(separator: ", "))-file")
            }
            let isolated = pawns.filter { p in
                (p.file == 0 || fileCounts[p.file - 1] == 0) && (p.file == 7 || fileCounts[p.file + 1] == 0)
            }.map(\.algebraic)
            if !isolated.isEmpty {
                tags.append("\(color.displayName) has isolated pawn(s) on \(isolated.joined(separator: ", "))")
            }
            let passed = pawns.filter { p in
                !oppPawns.contains { op in
                    abs(op.file - p.file) <= 1 && (color == .white ? op.rank > p.rank : op.rank < p.rank)
                }
            }.map(\.algebraic)
            if !passed.isEmpty {
                tags.append("\(color.displayName) has a passed pawn on \(passed.joined(separator: ", "))")
            }
        }
        return Array(tags.prefix(4))
    }

    private static func detectHangingPieces(_ pos: ChessPosition) -> [MotifFinding] {
        var out: [MotifFinding] = []
        for idx in 0..<64 {
            guard let p = pos.squares[idx], p.kind != .king, let sq = SquareCoord.fromIndex(idx) else { continue }
            let attackers = pos.attackers(of: sq, by: p.color.opposite)
            if attackers.isEmpty { continue }
            let defenders = pos.attackers(of: sq, by: p.color)
            if defenders.isEmpty {
                out.append(MotifFinding(
                    motif: .hangingPiece,
                    side: p.color,
                    squares: [sq] + Array(attackers.prefix(1)),
                    summary: "\(p.color.displayName)'s \(p.kind.displayName) on \(sq.algebraic) is undefended and attacked from \(attackers.map(\.algebraic).joined(separator: ", ")).",
                    isCritical: p.kind.centipawnValue >= 300
                ))
            } else {
                let minAttackerVal = attackers.compactMap { pos.piece(at: $0)?.kind.centipawnValue }.min() ?? 9999
                if minAttackerVal < p.kind.centipawnValue && p.kind.centipawnValue >= 300 {
                    out.append(MotifFinding(
                        motif: .hangingPiece,
                        side: p.color,
                        squares: [sq] + Array(attackers.prefix(1)),
                        summary: "\(p.color.displayName)'s \(p.kind.displayName) on \(sq.algebraic) is attacked by a lower-value piece.",
                        isCritical: false
                    ))
                }
            }
        }
        return Array(out.prefix(3))
    }

    private static func detectForks(_ pos: ChessPosition) -> [MotifFinding] {
        var out: [MotifFinding] = []
        for idx in 0..<64 {
            guard let attacker = pos.squares[idx], attacker.kind != .king,
                  let attackerSq = SquareCoord.fromIndex(idx) else { continue }
            var targets: [SquareCoord] = []
            for tIdx in 0..<64 {
                guard let target = pos.squares[tIdx], target.color == attacker.color.opposite,
                      let tSq = SquareCoord.fromIndex(tIdx) else { continue }
                let highValue = target.kind == .king || target.kind == .queen || target.kind == .rook
                let undefendedMinor = (target.kind == .bishop || target.kind == .knight) && pos.attackers(of: tSq, by: target.color).isEmpty
                guard highValue || undefendedMinor else { continue }
                if pos.attackers(of: tSq, by: attacker.color).contains(attackerSq) {
                    targets.append(tSq)
                }
            }
            if targets.count >= 2 {
                out.append(MotifFinding(
                    motif: .fork,
                    side: attacker.color,
                    squares: [attackerSq] + targets,
                    summary: "\(attacker.color.displayName)'s \(attacker.kind.displayName) on \(attackerSq.algebraic) forks targets on \(targets.map(\.algebraic).joined(separator: " and ")).",
                    isCritical: true
                ))
            }
        }
        return Array(out.prefix(2))
    }

    private static func detectPinsAndSkewers(_ pos: ChessPosition) -> [MotifFinding] {
        var out: [MotifFinding] = []
        let ortho = [(1, 0), (-1, 0), (0, 1), (0, -1)]
        let diag = [(1, 1), (1, -1), (-1, 1), (-1, -1)]

        for idx in 0..<64 {
            guard let slider = pos.squares[idx],
                  slider.kind == .bishop || slider.kind == .rook || slider.kind == .queen,
                  let from = SquareCoord.fromIndex(idx) else { continue }
            let dirs = slider.kind == .bishop ? diag : slider.kind == .rook ? ortho : ortho + diag

            for (df, dr) in dirs {
                var first: (SquareCoord, ChessPiece)?
                var second: (SquareCoord, ChessPiece)?
                var step = 1
                while let sq = SquareCoord(file: from.file + df * step, rank: from.rank + dr * step) {
                    if let p = pos.piece(at: sq) {
                        if first == nil { first = (sq, p) }
                        else { second = (sq, p); break }
                    }
                    step += 1
                }
                if let f = first, let s = second, f.1.color == slider.color.opposite, s.1.color == slider.color.opposite {
                    if s.1.kind == .king || s.1.kind.centipawnValue > f.1.kind.centipawnValue + 100 {
                        out.append(MotifFinding(
                            motif: .pin,
                            side: slider.color,
                            squares: [from, f.0, s.0],
                            summary: "\(slider.color.displayName)'s \(slider.kind.displayName) on \(from.algebraic) pins \(f.1.kind.displayName) (\(f.0.algebraic)) to \(s.1.kind.displayName) (\(s.0.algebraic)).",
                            isCritical: s.1.kind == .king
                        ))
                    } else if f.1.kind.centipawnValue > s.1.kind.centipawnValue + 150 && f.1.kind.centipawnValue >= 500 {
                        out.append(MotifFinding(
                            motif: .skewer,
                            side: slider.color,
                            squares: [from, f.0, s.0],
                            summary: "\(slider.color.displayName)'s \(slider.kind.displayName) on \(from.algebraic) skewers \(f.1.kind.displayName) (\(f.0.algebraic)) in front of \(s.1.kind.displayName) (\(s.0.algebraic)).",
                            isCritical: false
                        ))
                    }
                }
            }
        }
        return Array(out.prefix(2))
    }

    private static func detectBackRank(_ pos: ChessPosition) -> [MotifFinding] {
        var out: [MotifFinding] = []
        for color in PieceColor.allCases {
            guard let kSq = pos.findKing(color) else { continue }
            let back = color == .white ? 0 : 7
            let esc = color == .white ? 1 : 6
            guard kSq.rank == back else { continue }
            var blocked = 0
            for df in -1...1 {
                guard let sq = SquareCoord(file: kSq.file + df, rank: esc) else { blocked += 1; continue }
                if let p = pos.piece(at: sq), p.color == color, p.kind == .pawn { blocked += 1 }
            }
            if blocked >= 3 {
                out.append(MotifFinding(
                    motif: .backRank,
                    side: color,
                    squares: [kSq],
                    summary: "\(color.displayName)'s king on \(kSq.algebraic) has no back-rank escape square (luft).",
                    isCritical: false
                ))
            }
        }
        return out
    }
}
