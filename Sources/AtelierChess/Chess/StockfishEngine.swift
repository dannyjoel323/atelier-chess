import Foundation

public enum AIPersonalityID: String, CaseIterable, Codable, Identifiable, Sendable {
    case aggressor
    case defender
    case strategist
    case tactician
    case beginnerCoach = "beginner-coach"
    case grandmaster

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .beginnerCoach: return "Coach Elena · Beginner (850)"
        case .defender: return "Tigran · The Defender (1680)"
        case .aggressor: return "Mikhail · The Aggressor (1750)"
        case .strategist: return "Anatoly · The Strategist (1850)"
        case .tactician: return "Judit · The Tactician (1950)"
        case .grandmaster: return "Magnus · Grandmaster (2850)"
        }
    }

    public var shortName: String {
        switch self {
        case .beginnerCoach: return "Coach Elena"
        case .defender: return "Tigran"
        case .aggressor: return "Mikhail"
        case .strategist: return "Anatoly"
        case .tactician: return "Judit"
        case .grandmaster: return "Magnus"
        }
    }

    public var elo: Int {
        switch self {
        case .beginnerCoach: return 850
        case .defender: return 1680
        case .aggressor: return 1750
        case .strategist: return 1850
        case .tactician: return 1950
        case .grandmaster: return 2850
        }
    }

    public var movetimeMs: Int {
        switch self {
        case .beginnerCoach: return 450
        case .defender, .aggressor: return 750
        case .strategist, .tactician: return 900
        case .grandmaster: return 1300
        }
    }

    public var maxCpTolerance: Int {
        switch self {
        case .beginnerCoach: return 210
        case .aggressor: return 55
        case .defender: return 35
        case .strategist: return 28
        case .tactician: return 25
        case .grandmaster: return 0
        }
    }
}

public actor StockfishEngine {
    public static let shared = StockfishEngine()

    private var process: Process?
    private var stdinPipe: Pipe?
    private var stdoutLines: AsyncStream<String>.Iterator?
    private var isStockfishReady = false
    private var stockfishUnavailable = false
    private var isBusy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    private func acquireLock() async {
        if !isBusy {
            isBusy = true
            return
        }
        await withCheckedContinuation { cont in
            waiters.append(cont)
        }
    }

    private func releaseLock() {
        if waiters.isEmpty {
            isBusy = false
        } else {
            let next = waiters.removeFirst()
            next.resume()
        }
    }

    private static func findNodeBinary() -> String? {
        let candidates = ["/usr/local/bin/node", "/opt/homebrew/bin/node", "/usr/bin/node"]
        for c in candidates where FileManager.default.isExecutableFile(atPath: c) {
            return c
        }
        return nil
    }

    private static func findStockfishScript() -> String? {
        if let res = Bundle.main.resourceURL?.appendingPathComponent("stockfish/stockfish-19-lite-single.js").path,
           FileManager.default.fileExists(atPath: res) {
            return res
        }
        // Development fallbacks: look for the vendored engine relative to the
        // working directory and to the executable (e.g. `.build/release/AtelierChess`).
        let relative = "Vendor/stockfish/stockfish-19-lite-single.js"
        var candidates: [String] = [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(relative).path
        ]
        var dir = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL.deletingLastPathComponent()
        for _ in 0..<4 {
            candidates.append(dir.appendingPathComponent(relative).path)
            dir = dir.deletingLastPathComponent()
        }
        for p in candidates where FileManager.default.fileExists(atPath: p) {
            return p
        }
        return nil
    }

    private func ensureProcess() async -> Bool {
        if isStockfishReady, let proc = process, proc.isRunning {
            return true
        }
        if stockfishUnavailable { return false }

        guard let nodePath = Self.findNodeBinary(),
              let scriptPath = Self.findStockfishScript() else {
            stockfishUnavailable = true
            return false
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: nodePath)
        proc.arguments = [scriptPath]

        let inPipe = Pipe()
        let outPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = Pipe()

        let box = PipeLineBox()
        let stream = AsyncStream<String> { continuation in
            outPipe.fileHandleForReading.readabilityHandler = { handle in
                let chunk = handle.availableData
                if chunk.isEmpty {
                    handle.readabilityHandler = nil
                    continuation.finish()
                    return
                }
                for str in box.appendAndDrainLines(chunk) {
                    continuation.yield(str)
                }
            }
        }

        do {
            try proc.run()
        } catch {
            stockfishUnavailable = true
            return false
        }

        self.process = proc
        self.stdinPipe = inPipe
        self.stdoutLines = stream.makeAsyncIterator()

        send("uci")
        while let line = await nextLine() {
            if line == "uciok" { break }
        }
        send("setoption name Hash value 32")
        send("isready")
        while let line = await nextLine() {
            if line == "readyok" { break }
        }
        isStockfishReady = true
        return true
    }

    private func send(_ cmd: String) {
        guard let data = (cmd + "\n").data(using: .utf8) else { return }
        try? stdinPipe?.fileHandleForWriting.write(contentsOf: data)
    }

    private func nextLine() async -> String? {
        var iter = stdoutLines
        let next = await iter?.next()
        stdoutLines = iter
        return next
    }

    public func shutdown() {
        if let proc = process, proc.isRunning {
            send("quit")
            proc.terminate()
        }
        process = nil
        stdinPipe = nil
        stdoutLines = nil
        isStockfishReady = false
    }

    private func resetCrashedProcess() {
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
        process = nil
        stdinPipe = nil
        stdoutLines = nil
        isStockfishReady = false
    }

    public func analyzePosition(
        fen: String,
        movetimeMs: Int = 600,
        multiPV: Int = 3,
        limitElo: Int? = nil
    ) async -> EngineAnalysis {
        guard let pos = ChessPosition(fen: fen) else {
            return EngineAnalysis(fen: fen, depth: 0, bestMoveUci: "", bestMoveSan: "", cpWhite: 0, mateWhite: nil, winProbWhite: 50, lines: [])
        }
        if pos.outcome.isOver {
            let mateScore: Int?
            let cp: Int
            if case .checkmate(let w) = pos.outcome {
                mateScore = w == .white ? 1 : -1
                cp = w == .white ? 2000 : -2000
            } else {
                mateScore = nil
                cp = 0
            }
            return EngineAnalysis(fen: fen, depth: 0, bestMoveUci: "", bestMoveSan: "", cpWhite: cp, mateWhite: mateScore, winProbWhite: cpToWinProb(cp), lines: [])
        }

        // Serialize all Stockfish UCI I/O across actor suspension points (prevents actor reentrancy collisions)
        await acquireLock()
        defer { releaseLock() }

        if await ensureProcess() {
            let clampedPV = max(1, min(6, multiPV))
            let clampedMoveMs = max(80, movetimeMs)
            send("setoption name MultiPV value \(clampedPV)")
            if let elo = limitElo, elo < 2600 {
                let cElo = max(1320, min(2850, elo))
                send("setoption name UCI_LimitStrength value true")
                send("setoption name UCI_Elo value \(cElo)")
            } else {
                send("setoption name UCI_LimitStrength value false")
            }
            send("position fen \(fen)")
            send("go movetime \(clampedMoveMs)")

            var pvMap: [Int: EngineLine] = [:]
            var maxDepth = 0
            var fallbackBest = ""
            var sawBestMove = false

            // Watchdog task sends "stop" if Stockfish stalls past movetime + 3000ms
            let watchdog = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(clampedMoveMs + 3000) * 1_000_000)
                if !Task.isCancelled {
                    await self?.send("stop")
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    if !Task.isCancelled {
                        await self?.resetCrashedProcess()
                    }
                }
            }

            while let line = await nextLine() {
                if line.hasPrefix("info ") && line.contains(" pv ") {
                    if let parsed = parseInfoLine(line, fen: fen, turn: pos.turn) {
                        maxDepth = max(maxDepth, parsed.depth)
                        pvMap[parsed.multiPV] = parsed
                    }
                } else if line.hasPrefix("bestmove") {
                    let parts = line.split(separator: " ")
                    if parts.count >= 2 { fallbackBest = String(parts[1]) }
                    sawBestMove = true
                    break
                }
            }
            watchdog.cancel()

            if !sawBestMove {
                // Subprocess hit EOF unexpectedly; reset so next call relaunches cleanly
                resetCrashedProcess()
            }

            var lines = pvMap.values.sorted { $0.multiPV < $1.multiPV }
            if lines.isEmpty && !fallbackBest.isEmpty && fallbackBest != "(none)" {
                let san = ChessPosition.pvUciToSan(fen: fen, pvUci: [fallbackBest])
                lines.append(EngineLine(multiPV: 1, depth: maxDepth, cpWhite: 0, mateWhite: nil, winProbWhite: 50, pvUci: [fallbackBest], pvSan: san))
            }
            if !lines.isEmpty {
                let top = lines.first
                return EngineAnalysis(
                    fen: fen,
                    depth: maxDepth,
                    bestMoveUci: top?.bestMoveUci ?? fallbackBest,
                    bestMoveSan: top?.bestMoveSan ?? fallbackBest,
                    cpWhite: top?.cpWhite ?? 0,
                    mateWhite: top?.mateWhite,
                    winProbWhite: top?.winProbWhite ?? 50,
                    lines: lines
                )
            }
        }

        // Pure Swift fallback if Node/Stockfish unavailable or crashed
        return SwiftFallbackSearch.analyze(pos, multiPV: multiPV)
    }

    public func computeAIMove(fen: String, personality: AIPersonalityID) async -> (uci: String, san: String, analysis: EngineAnalysis) {
        let multiPV = personality == .grandmaster ? 1 : (personality == .beginnerCoach ? 6 : 5)
        let limitElo: Int? = personality.elo >= 1320 && personality != .grandmaster ? personality.elo : nil
        let analysis = await analyzePosition(fen: fen, movetimeMs: personality.movetimeMs, multiPV: multiPV, limitElo: limitElo)

        guard !analysis.lines.isEmpty else {
            if let pos = ChessPosition(fen: fen), let fallback = pos.legalMoves().first {
                return (fallback.uci, pos.san(for: fallback), analysis)
            }
            return ("", "", analysis)
        }

        let chosen = selectPersonalityLine(fen: fen, lines: analysis.lines, personality: personality)
        return (chosen.bestMoveUci, chosen.bestMoveSan, analysis)
    }

    public func selectPersonalityLine(fen: String, lines: [EngineLine], personality: AIPersonalityID) -> EngineLine {
        guard personality != .grandmaster, lines.count > 1, let base = ChessPosition(fen: fen) else {
            return lines[0]
        }

        let aiColor = base.turn
        func perspCp(_ l: EngineLine) -> Int {
            let raw = l.mateWhite.map { $0 > 0 ? 5000 - $0 * 10 : -5000 - $0 * 10 } ?? l.cpWhite
            return aiColor == .white ? raw : -raw
        }

        let topScore = perspCp(lines[0])
        let pool = lines.filter { topScore - perspCp($0) <= personality.maxCpTolerance }
        let candidates = pool.isEmpty ? [lines[0]] : pool

        if personality == .beginnerCoach && candidates.count > 1 && Int.random(in: 0..<4) == 0 {
            return candidates[Int.random(in: 1..<candidates.count)]
        }

        let oppKing = base.findKing(aiColor.opposite) ?? SquareCoord(file: 4, rank: aiColor == .white ? 7 : 0)!
        var bestLine = candidates[0]
        var bestTotal = -Double.infinity

        for line in candidates {
            guard let m = base.move(uci: line.bestMoveUci) else { continue }
            let after = base.applying(m)
            if case .checkmate = after.outcome { return line }

            var style = 0.0
            let isCheck = after.isInCheck()
            let dist = abs(m.to.file - oppKing.file) + abs(m.to.rank - oppKing.rank)
            let isCenter = ["d4", "e4", "d5", "e5", "c4", "f4", "c5", "f5"].contains(m.to.algebraic)
            let isDev = (m.piece == .knight || m.piece == .bishop) && (m.from.rank == 0 || m.from.rank == 7)

            switch personality {
            case .aggressor:
                if isCheck { style += 42 }
                if m.isCapture { style += 22 }
                style += Double(max(0, 7 - dist)) * 7.5
                if m.captured == .queen { style -= 30 }
            case .defender:
                if m.isCastle { style += 50 }
                if m.captured == .queen { style += 40 }
                if isCenter { style += 16 }
                if isDev { style += 18 }
            case .strategist:
                if isCenter { style += 42 }
                if isDev { style += 30 }
                if m.isCastle { style += 28 }
            case .tactician:
                if isCheck { style += 34 }
                if m.isCapture { style += 30 }
                if isCenter { style += 24 }
                if isDev { style += 28 }
            case .beginnerCoach:
                if isDev { style += 28 }
                if isCenter { style += 22 }
                if m.isCastle { style += 24 }
            case .grandmaster:
                break
            }

            let evalPenalty = Double(topScore - perspCp(line)) * 0.85
            let total = style - evalPenalty
            if total > bestTotal {
                bestTotal = total
                bestLine = line
            }
        }
        return bestLine
    }

    private func parseInfoLine(_ raw: String, fen: String, turn: PieceColor) -> EngineLine? {
        guard let pvRange = raw.range(of: " pv ") else { return nil }
        let header = String(raw[..<pvRange.lowerBound])
        let pvStr = String(raw[pvRange.upperBound...])
        let tokens = header.split(separator: " ").map(String.init)

        var depth = 1
        var multiPV = 1
        var cpRaw: Int?
        var mateRaw: Int?

        var i = 0
        while i < tokens.count {
            switch tokens[i] {
            case "depth":
                if i + 1 < tokens.count { depth = Int(tokens[i + 1]) ?? 1; i += 1 }
            case "multipv":
                if i + 1 < tokens.count { multiPV = Int(tokens[i + 1]) ?? 1; i += 1 }
            case "cp":
                if i + 1 < tokens.count { cpRaw = Int(tokens[i + 1]); i += 1 }
            case "mate":
                if i + 1 < tokens.count { mateRaw = Int(tokens[i + 1]); i += 1 }
            default:
                break
            }
            i += 1
        }

        let cpWhite: Int
        let mateWhite: Int?
        if let m = mateRaw {
            let mw = turn == .white ? m : -m
            mateWhite = mw
            cpWhite = mw > 0 ? 1900 - abs(mw) * 10 : -1900 + abs(mw) * 10
        } else if let cp = cpRaw {
            mateWhite = nil
            cpWhite = turn == .white ? cp : -cp
        } else {
            return nil
        }

        let pvUci = pvStr.split(separator: " ").prefix(8).map(String.init)
        let pvSan = ChessPosition.pvUciToSan(fen: fen, pvUci: pvUci)
        guard !pvSan.isEmpty else { return nil }

        return EngineLine(
            multiPV: multiPV,
            depth: depth,
            cpWhite: cpWhite,
            mateWhite: mateWhite,
            winProbWhite: cpToWinProb(cpWhite),
            pvUci: pvUci,
            pvSan: pvSan
        )
    }
}

private enum SwiftFallbackSearch {
    static func analyze(_ pos: ChessPosition, multiPV: Int) -> EngineAnalysis {
        let legal = pos.legalMoves()
        var scored: [(ChessMove, Int)] = []
        for m in legal {
            let next = pos.applying(m)
            let score = -alphabeta(next, depth: 2, alpha: -50000, beta: 50000)
            let cpWhite = pos.turn == .white ? score : -score
            scored.append((m, cpWhite))
        }
        scored.sort { pos.turn == .white ? $0.1 > $1.1 : $0.1 < $1.1 }
        let lines = scored.prefix(multiPV).enumerated().map { idx, item in
            let san = pos.san(for: item.0, cachedLegalMoves: legal)
            return EngineLine(multiPV: idx + 1, depth: 3, cpWhite: item.1, mateWhite: nil, winProbWhite: cpToWinProb(item.1), pvUci: [item.0.uci], pvSan: [san])
        }
        let top = lines.first
        return EngineAnalysis(fen: pos.fen, depth: 3, bestMoveUci: top?.bestMoveUci ?? "", bestMoveSan: top?.bestMoveSan ?? "", cpWhite: top?.cpWhite ?? 0, mateWhite: nil, winProbWhite: top?.winProbWhite ?? 50, lines: lines)
    }

    private static func alphabeta(_ pos: ChessPosition, depth: Int, alpha: Int, beta: Int) -> Int {
        let legal = pos.legalMoves()
        if legal.isEmpty {
            return pos.isInCheck() ? -20000 - depth : 0
        }
        if depth == 0 {
            return evaluateStatic(pos)
        }
        var a = alpha
        var best = -30000
        for m in legal {
            let val = -alphabeta(pos.applying(m), depth: depth - 1, alpha: -beta, beta: -a)
            if val > best { best = val }
            if val > a { a = val }
            if a >= beta { break }
        }
        return best
    }

    private static func evaluateStatic(_ pos: ChessPosition) -> Int {
        var score = 0
        for idx in 0..<64 {
            guard let p = pos.squares[idx] else { continue }
            let val = p.kind.centipawnValue
            score += p.color == pos.turn ? val : -val
        }
        return score
    }
}

private final class PipeLineBox: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = Data()

    func appendAndDrainLines(_ chunk: Data) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        buffer.append(chunk)
        var lines: [String] = []
        while let nlRange = buffer.range(of: Data([0x0A])) {
            let lineData = buffer.subdata(in: 0..<nlRange.lowerBound)
            buffer.removeSubrange(0..<nlRange.upperBound)
            if let str = String(data: lineData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !str.isEmpty {
                lines.append(str)
            }
        }
        return lines
    }
}
