import Foundation

public enum PieceColor: String, Codable, CaseIterable, Sendable {
    case white = "w"
    case black = "b"

    public var opposite: PieceColor {
        self == .white ? .black : .white
    }

    public var displayName: String {
        self == .white ? "White" : "Black"
    }
}

public enum PieceKind: String, Codable, CaseIterable, Sendable {
    case pawn = "p"
    case knight = "n"
    case bishop = "b"
    case rook = "r"
    case queen = "q"
    case king = "k"

    public var displayName: String {
        switch self {
        case .pawn: return "pawn"
        case .knight: return "knight"
        case .bishop: return "bishop"
        case .rook: return "rook"
        case .queen: return "queen"
        case .king: return "king"
        }
    }

    public var pointValue: Int {
        switch self {
        case .pawn: return 1
        case .knight, .bishop: return 3
        case .rook: return 5
        case .queen: return 9
        case .king: return 0
        }
    }

    public var centipawnValue: Int {
        switch self {
        case .pawn: return 100
        case .knight: return 320
        case .bishop: return 330
        case .rook: return 500
        case .queen: return 900
        case .king: return 20000
        }
    }

    public var sanLetter: String {
        switch self {
        case .pawn: return ""
        case .knight: return "N"
        case .bishop: return "B"
        case .rook: return "R"
        case .queen: return "Q"
        case .king: return "K"
        }
    }
}

public struct ChessPiece: Equatable, Codable, Sendable {
    public let color: PieceColor
    public let kind: PieceKind

    public init(color: PieceColor, kind: PieceKind) {
        self.color = color
        self.kind = kind
    }

    public var fenChar: Character {
        let ch = Character(kind.rawValue)
        return color == .white ? Character(ch.uppercased()) : ch
    }
}

public struct SquareCoord: Hashable, Codable, Sendable {
    public let file: Int // 0..7 (a..h)
    public let rank: Int // 0..7 (1..8)

    public init?(file: Int, rank: Int) {
        guard (0..<8).contains(file), (0..<8).contains(rank) else { return nil }
        self.file = file
        self.rank = rank
    }

    public init?(algebraic: String) {
        let s = algebraic.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard s.count == 2,
              let fAscii = s.first?.asciiValue,
              let rAscii = s.last?.asciiValue else { return nil }
        let f = Int(fAscii) - 97
        let r = Int(rAscii) - 49
        guard (0..<8).contains(f), (0..<8).contains(r) else { return nil }
        self.file = f
        self.rank = r
    }

    public var index: Int { rank * 8 + file }

    public static func fromIndex(_ idx: Int) -> SquareCoord? {
        guard (0..<64).contains(idx) else { return nil }
        return SquareCoord(file: idx % 8, rank: idx / 8)
    }

    public var algebraic: String {
        let fChar = Character(UnicodeScalar(97 + file)!)
        return "\(fChar)\(rank + 1)"
    }

    public var isLight: Bool {
        (file + rank) % 2 == 1
    }
}

public struct ChessMove: Equatable, Codable, Sendable {
    public let from: SquareCoord
    public let to: SquareCoord
    public let piece: PieceKind
    public let color: PieceColor
    public let captured: PieceKind?
    public let promotion: PieceKind?
    public let isEnPassant: Bool
    public let isCastleKingside: Bool
    public let isCastleQueenside: Bool

    public var isCastle: Bool { isCastleKingside || isCastleQueenside }
    public var isCapture: Bool { captured != nil || isEnPassant }

    public var uci: String {
        "\(from.algebraic)\(to.algebraic)\(promotion?.rawValue ?? "")"
    }
}

public struct CastlingRights: Equatable, Codable, Sendable {
    public var whiteKingside: Bool
    public var whiteQueenside: Bool
    public var blackKingside: Bool
    public var blackQueenside: Bool

    public static let all = CastlingRights(
        whiteKingside: true,
        whiteQueenside: true,
        blackKingside: true,
        blackQueenside: true
    )

    public static let none = CastlingRights(
        whiteKingside: false,
        whiteQueenside: false,
        blackKingside: false,
        blackQueenside: false
    )

    public var fenString: String {
        var s = ""
        if whiteKingside { s += "K" }
        if whiteQueenside { s += "Q" }
        if blackKingside { s += "k" }
        if blackQueenside { s += "q" }
        return s.isEmpty ? "-" : s
    }
}

public enum GameOutcome: Equatable, Sendable {
    case ongoing
    case checkmate(winner: PieceColor)
    case stalemate
    case insufficientMaterial
    case threefoldRepetition
    case fiftyMoveRule

    public var isOver: Bool {
        self != .ongoing
    }

    public var resultString: String {
        switch self {
        case .ongoing: return "*"
        case .checkmate(let w): return w == .white ? "1-0" : "0-1"
        case .stalemate, .insufficientMaterial, .threefoldRepetition, .fiftyMoveRule:
            return "1/2-1/2"
        }
    }

    public var label: String {
        switch self {
        case .ongoing: return ""
        case .checkmate(let w): return "Checkmate — \(w.displayName) wins"
        case .stalemate: return "Draw by stalemate"
        case .insufficientMaterial: return "Draw by insufficient material"
        case .threefoldRepetition: return "Draw by threefold repetition"
        case .fiftyMoveRule: return "Draw by 50-move rule"
        }
    }
}

public struct ChessPosition: Equatable, Sendable {
    public static let startingFEN = "rnbqkbnr/pppppppp/8/8/8/8/PPPP1PPP/RNBQKBNR w KQkq - 0 1"
        .replacingOccurrences(of: "PPPP1PPP", with: "PPPPPPPP") // canonical standard start

    public var squares: [ChessPiece?] // 64 elements, rank 0..7 * 8 + file 0..7
    public var turn: PieceColor
    public var castling: CastlingRights
    public var enPassantSquare: SquareCoord?
    public var halfmoveClock: Int
    public var fullmoveNumber: Int
    public var repetitionCounts: [String: Int]

    public init() {
        self = ChessPosition(fen: "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1")!
    }

    public init?(fen: String) {
        let trimmed = fen.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 4 else { return nil }

        let rows = parts[0].split(separator: "/")
        guard rows.count == 8 else { return nil }

        var board = Array<ChessPiece?>(repeating: nil, count: 64)
        var whiteKings = 0
        var blackKings = 0

        for (rOffset, rowStr) in rows.enumerated() {
            let rank = 7 - rOffset
            var file = 0
            for ch in rowStr {
                if let emptyCount = Int(String(ch)), (1...8).contains(emptyCount) {
                    file += emptyCount
                } else {
                    guard file < 8 else { return nil }
                    let color: PieceColor = ch.isUppercase ? .white : .black
                    guard let kind = PieceKind(rawValue: ch.lowercased()) else { return nil }
                    if kind == .king {
                        if color == .white { whiteKings += 1 } else { blackKings += 1 }
                    }
                    board[rank * 8 + file] = ChessPiece(color: color, kind: kind)
                    file += 1
                }
            }
            guard file == 8 else { return nil }
        }

        guard whiteKings == 1, blackKings == 1 else { return nil }
        guard let turnColor = PieceColor(rawValue: String(parts[1])) else { return nil }

        var rights = CastlingRights.none
        let castlingStr = String(parts[2])
        if castlingStr != "-" {
            rights.whiteKingside = castlingStr.contains("K")
            rights.whiteQueenside = castlingStr.contains("Q")
            rights.blackKingside = castlingStr.contains("k")
            rights.blackQueenside = castlingStr.contains("q")
        }

        let epStr = String(parts[3])
        let epSq: SquareCoord? = epStr == "-" ? nil : SquareCoord(algebraic: epStr)
        if epStr != "-" && epSq == nil { return nil }

        let half = parts.count > 4 ? (Int(parts[4]) ?? 0) : 0
        let full = parts.count > 5 ? max(1, Int(parts[5]) ?? 1) : 1

        self.squares = board
        self.turn = turnColor
        self.castling = rights
        self.enPassantSquare = epSq
        self.halfmoveClock = half
        self.fullmoveNumber = full
        self.repetitionCounts = [:]
        let key = self.repetitionKey
        self.repetitionCounts[key] = 1
    }

    public func piece(at sq: SquareCoord) -> ChessPiece? {
        squares[sq.index]
    }

    public func piece(at algebraic: String) -> ChessPiece? {
        guard let sq = SquareCoord(algebraic: algebraic) else { return nil }
        return squares[sq.index]
    }

    public var repetitionKey: String {
        "\(boardPlacementFEN) \(turn.rawValue) \(castling.fenString) \(enPassantSquare?.algebraic ?? "-")"
    }

    public var boardPlacementFEN: String {
        var ranks: [String] = []
        for rank in stride(from: 7, through: 0, by: -1) {
            var line = ""
            var empty = 0
            for file in 0..<8 {
                if let p = squares[rank * 8 + file] {
                    if empty > 0 { line += "\(empty)"; empty = 0 }
                    line.append(p.fenChar)
                } else {
                    empty += 1
                }
            }
            if empty > 0 { line += "\(empty)" }
            ranks.append(line)
        }
        return ranks.joined(separator: "/")
    }

    public var fen: String {
        "\(boardPlacementFEN) \(turn.rawValue) \(castling.fenString) \(enPassantSquare?.algebraic ?? "-") \(halfmoveClock) \(fullmoveNumber)"
    }

    public func findKing(_ color: PieceColor) -> SquareCoord? {
        for idx in 0..<64 {
            if let p = squares[idx], p.color == color, p.kind == .king {
                return SquareCoord.fromIndex(idx)
            }
        }
        return nil
    }

    public func attackers(of target: SquareCoord, by attackerColor: PieceColor) -> [SquareCoord] {
        var result: [SquareCoord] = []

        // Pawns
        let pawnDir = attackerColor == .white ? -1 : 1
        for df in [-1, 1] {
            if let sq = SquareCoord(file: target.file + df, rank: target.rank + pawnDir),
               let p = piece(at: sq), p.color == attackerColor, p.kind == .pawn {
                result.append(sq)
            }
        }

        // Knights
        let knightDeltas = [(-2, -1), (-2, 1), (-1, -2), (-1, 2), (1, -2), (1, 2), (2, -1), (2, 1)]
        for (df, dr) in knightDeltas {
            if let sq = SquareCoord(file: target.file + df, rank: target.rank + dr),
               let p = piece(at: sq), p.color == attackerColor, p.kind == .knight {
                result.append(sq)
            }
        }

        // Kings
        for df in -1...1 {
            for dr in -1...1 where !(df == 0 && dr == 0) {
                if let sq = SquareCoord(file: target.file + df, rank: target.rank + dr),
                   let p = piece(at: sq), p.color == attackerColor, p.kind == .king {
                    result.append(sq)
                }
            }
        }

        // Orthogonal sliders (Rook / Queen)
        for (df, dr) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
            var step = 1
            while let sq = SquareCoord(file: target.file + df * step, rank: target.rank + dr * step) {
                if let p = piece(at: sq) {
                    if p.color == attackerColor && (p.kind == .rook || p.kind == .queen) {
                        result.append(sq)
                    }
                    break
                }
                step += 1
            }
        }

        // Diagonal sliders (Bishop / Queen)
        for (df, dr) in [(1, 1), (1, -1), (-1, 1), (-1, -1)] {
            var step = 1
            while let sq = SquareCoord(file: target.file + df * step, rank: target.rank + dr * step) {
                if let p = piece(at: sq) {
                    if p.color == attackerColor && (p.kind == .bishop || p.kind == .queen) {
                        result.append(sq)
                    }
                    break
                }
                step += 1
            }
        }

        return result
    }

    public func isSquareAttacked(_ target: SquareCoord, by attackerColor: PieceColor) -> Bool {
        !attackers(of: target, by: attackerColor).isEmpty
    }

    public func isInCheck(_ color: PieceColor? = nil) -> Bool {
        let side = color ?? turn
        guard let kingSq = findKing(side) else { return false }
        return isSquareAttacked(kingSq, by: side.opposite)
    }

    private func pseudoLegalMoves(forSide side: PieceColor) -> [ChessMove] {
        var moves: [ChessMove] = []

        for idx in 0..<64 {
            guard let p = squares[idx], p.color == side,
                  let from = SquareCoord.fromIndex(idx) else { continue }

            switch p.kind {
            case .pawn:
                let dir = side == .white ? 1 : -1
                let startRank = side == .white ? 1 : 6
                let promoRank = side == .white ? 7 : 0

                if let one = SquareCoord(file: from.file, rank: from.rank + dir), piece(at: one) == nil {
                    if one.rank == promoRank {
                        for promo: PieceKind in [.queen, .rook, .bishop, .knight] {
                            moves.append(ChessMove(from: from, to: one, piece: .pawn, color: side, captured: nil, promotion: promo, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                        }
                    } else {
                        moves.append(ChessMove(from: from, to: one, piece: .pawn, color: side, captured: nil, promotion: nil, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                        if from.rank == startRank,
                           let two = SquareCoord(file: from.file, rank: from.rank + dir * 2),
                           piece(at: two) == nil {
                            moves.append(ChessMove(from: from, to: two, piece: .pawn, color: side, captured: nil, promotion: nil, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                        }
                    }
                }

                for df in [-1, 1] {
                    guard let capSq = SquareCoord(file: from.file + df, rank: from.rank + dir) else { continue }
                    if let target = piece(at: capSq), target.color == side.opposite {
                        if capSq.rank == promoRank {
                            for promo: PieceKind in [.queen, .rook, .bishop, .knight] {
                                moves.append(ChessMove(from: from, to: capSq, piece: .pawn, color: side, captured: target.kind, promotion: promo, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                            }
                        } else {
                            moves.append(ChessMove(from: from, to: capSq, piece: .pawn, color: side, captured: target.kind, promotion: nil, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                        }
                    } else if let ep = enPassantSquare, ep == capSq {
                        moves.append(ChessMove(from: from, to: capSq, piece: .pawn, color: side, captured: .pawn, promotion: nil, isEnPassant: true, isCastleKingside: false, isCastleQueenside: false))
                    }
                }

            case .knight:
                for (df, dr) in [(-2, -1), (-2, 1), (-1, -2), (-1, 2), (1, -2), (1, 2), (2, -1), (2, 1)] {
                    guard let to = SquareCoord(file: from.file + df, rank: from.rank + dr) else { continue }
                    if let target = piece(at: to) {
                        if target.color == side.opposite {
                            moves.append(ChessMove(from: from, to: to, piece: .knight, color: side, captured: target.kind, promotion: nil, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                        }
                    } else {
                        moves.append(ChessMove(from: from, to: to, piece: .knight, color: side, captured: nil, promotion: nil, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                    }
                }

            case .bishop, .rook, .queen:
                let dirs: [(Int, Int)]
                if p.kind == .bishop {
                    dirs = [(1, 1), (1, -1), (-1, 1), (-1, -1)]
                } else if p.kind == .rook {
                    dirs = [(1, 0), (-1, 0), (0, 1), (0, -1)]
                } else {
                    dirs = [(1, 1), (1, -1), (-1, 1), (-1, -1), (1, 0), (-1, 0), (0, 1), (0, -1)]
                }
                for (df, dr) in dirs {
                    var step = 1
                    while let to = SquareCoord(file: from.file + df * step, rank: from.rank + dr * step) {
                        if let target = piece(at: to) {
                            if target.color == side.opposite {
                                moves.append(ChessMove(from: from, to: to, piece: p.kind, color: side, captured: target.kind, promotion: nil, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                            }
                            break
                        } else {
                            moves.append(ChessMove(from: from, to: to, piece: p.kind, color: side, captured: nil, promotion: nil, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                        }
                        step += 1
                    }
                }

            case .king:
                for df in -1...1 {
                    for dr in -1...1 where !(df == 0 && dr == 0) {
                        guard let to = SquareCoord(file: from.file + df, rank: from.rank + dr) else { continue }
                        if let target = piece(at: to) {
                            if target.color == side.opposite {
                                moves.append(ChessMove(from: from, to: to, piece: .king, color: side, captured: target.kind, promotion: nil, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                            }
                        } else {
                            moves.append(ChessMove(from: from, to: to, piece: .king, color: side, captured: nil, promotion: nil, isEnPassant: false, isCastleKingside: false, isCastleQueenside: false))
                        }
                    }
                }

                // Castling
                let homeRank = side == .white ? 0 : 7
                if from.file == 4 && from.rank == homeRank && !isSquareAttacked(from, by: side.opposite) {
                    let canKingSide = side == .white ? castling.whiteKingside : castling.blackKingside
                    if canKingSide,
                       let fSq = SquareCoord(file: 5, rank: homeRank),
                       let gSq = SquareCoord(file: 6, rank: homeRank),
                       let hSq = SquareCoord(file: 7, rank: homeRank),
                       piece(at: fSq) == nil, piece(at: gSq) == nil,
                       let rook = piece(at: hSq), rook.color == side, rook.kind == .rook,
                       !isSquareAttacked(fSq, by: side.opposite),
                       !isSquareAttacked(gSq, by: side.opposite) {
                        moves.append(ChessMove(from: from, to: gSq, piece: .king, color: side, captured: nil, promotion: nil, isEnPassant: false, isCastleKingside: true, isCastleQueenside: false))
                    }

                    let canQueenSide = side == .white ? castling.whiteQueenside : castling.blackQueenside
                    if canQueenSide,
                       let dSq = SquareCoord(file: 3, rank: homeRank),
                       let cSq = SquareCoord(file: 2, rank: homeRank),
                       let bSq = SquareCoord(file: 1, rank: homeRank),
                       let aSq = SquareCoord(file: 0, rank: homeRank),
                       piece(at: dSq) == nil, piece(at: cSq) == nil, piece(at: bSq) == nil,
                       let rook = piece(at: aSq), rook.color == side, rook.kind == .rook,
                       !isSquareAttacked(dSq, by: side.opposite),
                       !isSquareAttacked(cSq, by: side.opposite) {
                        moves.append(ChessMove(from: from, to: cSq, piece: .king, color: side, captured: nil, promotion: nil, isEnPassant: false, isCastleKingside: false, isCastleQueenside: true))
                    }
                }
            }
        }

        return moves
    }

    public func applying(_ move: ChessMove) -> ChessPosition {
        var next = self
        next.squares[move.from.index] = nil

        if move.isEnPassant {
            let capRank = move.color == .white ? move.to.rank - 1 : move.to.rank + 1
            if let capSq = SquareCoord(file: move.to.file, rank: capRank) {
                next.squares[capSq.index] = nil
            }
        }

        let placedKind = move.promotion ?? move.piece
        next.squares[move.to.index] = ChessPiece(color: move.color, kind: placedKind)

        if move.isCastleKingside {
            let r = move.color == .white ? 0 : 7
            next.squares[r * 8 + 7] = nil
            next.squares[r * 8 + 5] = ChessPiece(color: move.color, kind: .rook)
        } else if move.isCastleQueenside {
            let r = move.color == .white ? 0 : 7
            next.squares[r * 8 + 0] = nil
            next.squares[r * 8 + 3] = ChessPiece(color: move.color, kind: .rook)
        }

        // Update castling rights
        if move.piece == .king {
            if move.color == .white {
                next.castling.whiteKingside = false
                next.castling.whiteQueenside = false
            } else {
                next.castling.blackKingside = false
                next.castling.blackQueenside = false
            }
        }
        if move.from.algebraic == "h1" || move.to.algebraic == "h1" { next.castling.whiteKingside = false }
        if move.from.algebraic == "a1" || move.to.algebraic == "a1" { next.castling.whiteQueenside = false }
        if move.from.algebraic == "h8" || move.to.algebraic == "h8" { next.castling.blackKingside = false }
        if move.from.algebraic == "a8" || move.to.algebraic == "a8" { next.castling.blackQueenside = false }

        // En passant square
        if move.piece == .pawn && abs(move.to.rank - move.from.rank) == 2 {
            next.enPassantSquare = SquareCoord(file: move.from.file, rank: (move.from.rank + move.to.rank) / 2)
        } else {
            next.enPassantSquare = nil
        }

        if move.piece == .pawn || move.isCapture {
            next.halfmoveClock = 0
        } else {
            next.halfmoveClock += 1
        }

        if move.color == .black {
            next.fullmoveNumber += 1
        }

        next.turn = move.color.opposite
        let key = next.repetitionKey
        next.repetitionCounts[key, default: 0] += 1
        return next
    }

    public func legalMoves() -> [ChessMove] {
        pseudoLegalMoves(forSide: turn).filter { move in
            let next = applying(move)
            return !next.isInCheck(move.color)
        }
    }

    public func legalMoves(from square: SquareCoord) -> [ChessMove] {
        legalMoves().filter { $0.from == square }
    }

    public func san(for move: ChessMove, cachedLegalMoves: [ChessMove]? = nil) -> String {
        let allLegal = cachedLegalMoves ?? legalMoves()
        var base: String
        if move.isCastleKingside {
            base = "O-O"
        } else if move.isCastleQueenside {
            base = "O-O-O"
        } else if move.piece == .pawn {
            if move.isCapture {
                base = "\(move.from.algebraic.first!)x\(move.to.algebraic)"
            } else {
                base = move.to.algebraic
            }
            if let promo = move.promotion {
                base += "=\(promo.sanLetter.isEmpty ? promo.rawValue.uppercased() : promo.sanLetter)"
            }
        } else {
            let sameTargetPeers = allLegal.filter {
                $0.piece == move.piece && $0.to == move.to && $0.from != move.from
            }
            var disambig = ""
            if !sameTargetPeers.isEmpty {
                let sameFile = sameTargetPeers.contains { $0.from.file == move.from.file }
                let sameRank = sameTargetPeers.contains { $0.from.rank == move.from.rank }
                if !sameFile {
                    disambig = String(move.from.algebraic.first!)
                } else if !sameRank {
                    disambig = String(move.from.algebraic.last!)
                } else {
                    disambig = move.from.algebraic
                }
            }
            let cap = move.isCapture ? "x" : ""
            base = "\(move.piece.sanLetter)\(disambig)\(cap)\(move.to.algebraic)"
        }

        let after = applying(move)
        if after.isInCheck() {
            if after.legalMoves().isEmpty {
                base += "#"
            } else {
                base += "+"
            }
        }
        return base
    }

    public func move(uci: String) -> ChessMove? {
        let clean = uci.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard clean.count >= 4 else { return nil }
        let fromStr = String(clean.prefix(2))
        let toStr = String(clean.dropFirst(2).prefix(2))
        let promoChar = clean.count > 4 ? String(clean.dropFirst(4).prefix(1)) : nil
        return legalMoves().first {
            $0.from.algebraic == fromStr &&
            $0.to.algebraic == toStr &&
            ($0.promotion?.rawValue == promoChar || (promoChar == nil && $0.promotion == nil))
        }
    }

    public func move(san inputSan: String) -> ChessMove? {
        var cleanInput = inputSan
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "+", with: "")
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: "!", with: "")
            .replacingOccurrences(of: "?", with: "")
            .replacingOccurrences(of: "0-0-0", with: "O-O-O")
            .replacingOccurrences(of: "0-0", with: "O-O")

        // Normalize promotion without '=' (e.g. e8Q or exd8N -> e8=Q / exd8=N)
        if !cleanInput.contains("="),
           let last = cleanInput.last,
           ["Q", "R", "B", "N"].contains(last),
           cleanInput.count >= 3,
           let rankChar = cleanInput.dropLast().last,
           rankChar == "8" || rankChar == "1" {
            cleanInput = String(cleanInput.dropLast()) + "=" + String(last)
        }

        let all = legalMoves()
        for m in all {
            let candidateSan = san(for: m, cachedLegalMoves: all)
                .replacingOccurrences(of: "+", with: "")
                .replacingOccurrences(of: "#", with: "")
            if candidateSan == cleanInput {
                return m
            }
        }
        return nil
    }

    public var isInsufficientMaterial: Bool {
        var whites: [(PieceKind, SquareCoord)] = []
        var blacks: [(PieceKind, SquareCoord)] = []
        for idx in 0..<64 {
            guard let p = squares[idx], let sq = SquareCoord.fromIndex(idx) else { continue }
            if p.kind == .pawn || p.kind == .rook || p.kind == .queen { return false }
            if p.kind != .king {
                if p.color == .white { whites.append((p.kind, sq)) }
                else { blacks.append((p.kind, sq)) }
            }
        }
        if whites.isEmpty && blacks.isEmpty { return true }
        if whites.count == 1 && blacks.isEmpty { return true }
        if blacks.count == 1 && whites.isEmpty { return true }
        if whites.count == 1 && blacks.count == 1,
           whites[0].0 == .bishop && blacks[0].0 == .bishop {
            return whites[0].1.isLight == blacks[0].1.isLight
        }
        return false
    }

    public var outcome: GameOutcome {
        let legal = legalMoves()
        if legal.isEmpty {
            return isInCheck() ? .checkmate(winner: turn.opposite) : .stalemate
        }
        if isInsufficientMaterial { return .insufficientMaterial }
        if halfmoveClock >= 100 { return .fiftyMoveRule }
        if (repetitionCounts[repetitionKey] ?? 0) >= 3 { return .threefoldRepetition }
        return .ongoing
    }

    public func materialAndCaptures() -> (whiteScore: Int, blackScore: Int, capturedByWhite: [PieceKind], capturedByBlack: [PieceKind]) {
        let start: [PieceKind: Int] = [.pawn: 8, .knight: 2, .bishop: 2, .rook: 2, .queen: 1, .king: 1]
        var curW: [PieceKind: Int] = [:]
        var curB: [PieceKind: Int] = [:]
        for p in squares.compactMap({ $0 }) {
            if p.color == .white { curW[p.kind, default: 0] += 1 }
            else { curB[p.kind, default: 0] += 1 }
        }
        var wScore = 0
        var bScore = 0
        var capW: [PieceKind] = []
        var capB: [PieceKind] = []
        for kind: PieceKind in [.queen, .rook, .bishop, .knight, .pawn] {
            let wc = curW[kind, default: 0]
            let bc = curB[kind, default: 0]
            wScore += wc * kind.pointValue
            bScore += bc * kind.pointValue
            for _ in 0..<max(0, start[kind, default: 0] - bc) { capW.append(kind) }
            for _ in 0..<max(0, start[kind, default: 0] - wc) { capB.append(kind) }
        }
        return (wScore, bScore, capW, capB)
    }

    public static func pvUciToSan(fen: String, pvUci: [String]) -> [String] {
        guard var pos = ChessPosition(fen: fen) else { return [] }
        var out: [String] = []
        for uci in pvUci {
            guard let m = pos.move(uci: uci) else { break }
            out.append(pos.san(for: m))
            pos = pos.applying(m)
        }
        return out
    }

    public static func parsePGN(_ pgn: String) -> (headers: [String: String], moves: [(ply: Int, san: String, move: ChessMove, before: ChessPosition, after: ChessPosition)])? {
        var headers: [String: String] = [:]
        var bodyLines: [String] = []
        for line in pgn.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("[") && trimmed.hasSuffix("]") {
                let inner = trimmed.dropFirst().dropLast()
                if let firstSpace = inner.firstIndex(of: " ") {
                    let key = String(inner[..<firstSpace])
                    let val = String(inner[inner.index(after: firstSpace)...]).trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
                    headers[key] = val
                }
            } else if !trimmed.isEmpty {
                // Strip ';' end-of-line comments cleanly even when ';' is at column 0
                let cleanLine: String
                if let semi = trimmed.firstIndex(of: ";") {
                    cleanLine = String(trimmed[..<semi]).trimmingCharacters(in: .whitespaces)
                } else {
                    cleanLine = trimmed
                }
                if !cleanLine.isEmpty { bodyLines.append(cleanLine) }
            }
        }

        let joined = bodyLines.joined(separator: " ")
        // Strip {...} brace comments and nested (...) RAV sidelines in a single balanced pass
        var stripped = ""
        stripped.reserveCapacity(joined.count)
        var inBrace = false
        var parenDepth = 0
        for ch in joined {
            if inBrace {
                if ch == "}" { inBrace = false }
                continue
            }
            if ch == "{" {
                inBrace = true
                continue
            }
            if ch == "(" {
                parenDepth += 1
                continue
            }
            if ch == ")" {
                if parenDepth > 0 { parenDepth -= 1 }
                continue
            }
            if parenDepth == 0 {
                stripped.append(ch)
            }
        }

        let tokens = stripped.split(whereSeparator: { $0.isWhitespace }).map(String.init)

        var pos = headers["FEN"].flatMap { ChessPosition(fen: $0) } ?? ChessPosition()
        var out: [(Int, String, ChessMove, ChessPosition, ChessPosition)] = []
        var ply = 0

        for raw in tokens {
            if raw == "*" || raw == "1-0" || raw == "0-1" || raw == "1/2-1/2" { break }
            // Strip move number prefixes like "1." or "12..."
            var token = raw
            if let dotIdx = token.lastIndex(of: ".") {
                let prefix = String(token[..<dotIdx]).replacingOccurrences(of: ".", with: "")
                if Int(prefix) != nil {
                    token = String(token[token.index(after: dotIdx)...])
                }
            }
            if token.isEmpty || token.hasPrefix("$") { continue }
            guard let m = pos.move(san: token) else { break }
            let sanStr = pos.san(for: m)
            let after = pos.applying(m)
            ply += 1
            out.append((ply, sanStr, m, pos, after))
            pos = after
        }

        return out.isEmpty ? nil : (headers, out)
    }

    public static func formatPGN(movesSan: [String], result: String = "*") -> String {
        var chunks: [String] = []
        for i in stride(from: 0, to: movesSan.count, by: 2) {
            let num = i / 2 + 1
            if i + 1 < movesSan.count {
                chunks.append("\(num). \(movesSan[i]) \(movesSan[i + 1])")
            } else {
                chunks.append("\(num). \(movesSan[i])")
            }
        }
        if result != "*" { chunks.append(result) }
        return chunks.joined(separator: " ")
    }
}

public func cpToWinProb(_ cp: Int) -> Double {
    let clamped = Double(max(-2000, min(2000, cp)))
    return 50.0 + 50.0 * (2.0 / (1.0 + exp(-0.00368208 * clamped)) - 1.0)
}

public func winProbLossToAccuracy(_ loss: Double) -> Double {
    if loss <= 0 { return 100.0 }
    let raw = 103.1668 * exp(-0.04354 * loss) - 3.1669
    return max(0.0, min(100.0, (raw * 10.0).rounded() / 10.0))
}
