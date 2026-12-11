import Foundation
import SwiftUI

public enum BoardEdition: String, CaseIterable, Codable, Identifiable, Sendable {
    case cyber
    case bubblegum
    case ice
    case acid
    case studio

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .cyber: return "Cyber Grid"
        case .bubblegum: return "Bubblegum Pop"
        case .ice: return "Chrome Ice"
        case .acid: return "Acid Rave"
        case .studio: return "Classic Studio"
        }
    }
}

public enum PlayMode: String, CaseIterable, Codable, Sendable {
    case vsAI = "vs AI"
    case passAndPlay = "Pass & Play"
    case customFEN = "Custom Position"
}

public enum TimeControlOption: String, CaseIterable, Identifiable, Sendable {
    case untimed = "Untimed"
    case bullet1 = "1 + 0"
    case blitz3 = "3 + 2"
    case blitz5 = "5 + 0"
    case rapid10 = "10 + 0"
    case rapid15 = "15 + 10"

    public var id: String { rawValue }

    public var initialSeconds: TimeInterval {
        switch self {
        case .untimed: return 0
        case .bullet1: return 60
        case .blitz3: return 180
        case .blitz5: return 300
        case .rapid10: return 600
        case .rapid15: return 900
        }
    }

    public var incrementSeconds: TimeInterval {
        switch self {
        case .blitz3: return 2
        case .rapid15: return 10
        default: return 0
        }
    }
}

public enum InspectorTab: String, CaseIterable, Sendable {
    case match = "Match"
    case coach = "Coach"
    case learn = "Learn"
    case puzzles = "Puzzles"
    case review = "Review"
}

public struct RecordedMove: Identifiable, Sendable {
    public let id = UUID()
    public let ply: Int
    public let san: String
    public let move: ChessMove
    public let fenBefore: String
    public let fenAfter: String
    public let posBefore: ChessPosition
    public let posAfter: ChessPosition
}

public struct MoveAnimationSpec: Equatable, Sendable {
    public let from: SquareCoord
    public let to: SquareCoord
    public let rookFrom: SquareCoord?
    public let rookTo: SquareCoord?
    public let id: UUID
}

public struct GameReviewEntry: Identifiable, Sendable {
    public let id = UUID()
    public let ply: Int
    public let san: String
    public let color: PieceColor
    public let fenBefore: String
    public let fenAfter: String
    public let cpWhite: Int
    public let mateWhite: Int?
    public let winProbWhite: Double
    public let winProbLoss: Double
    public let classification: MoveClassification
    public let accuracy: Double
    public let bestMoveSan: String
    public let bestMoveUci: String
}

public struct SavedProfileData: Codable, Sendable {
    public var rating: Int = 1000
    public var xp: Int = 0
    public var gamesPlayed: Int = 0
    public var wins: Int = 0
    public var losses: Int = 0
    public var draws: Int = 0
    public var puzzlesSolved: Int = 0
    public var completedLessonIds: [String] = []
    public var motifFailed: [String: Int] = [:]
    public var motifSolved: [String: Int] = [:]
    public var customPuzzles: [ChessPuzzle] = []
    // Arcade progression
    public var gauntletCleared: Int = 0          // number of bosses beaten (0...6)
    public var rushBest: Int = 0
    public var bestCombo: Int = 0
    public var achievements: [String] = []

    public init() {}

    // Tolerant decoding so profiles saved by older versions keep loading.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rating = try c.decodeIfPresent(Int.self, forKey: .rating) ?? 1000
        xp = try c.decodeIfPresent(Int.self, forKey: .xp) ?? 0
        gamesPlayed = try c.decodeIfPresent(Int.self, forKey: .gamesPlayed) ?? 0
        wins = try c.decodeIfPresent(Int.self, forKey: .wins) ?? 0
        losses = try c.decodeIfPresent(Int.self, forKey: .losses) ?? 0
        draws = try c.decodeIfPresent(Int.self, forKey: .draws) ?? 0
        puzzlesSolved = try c.decodeIfPresent(Int.self, forKey: .puzzlesSolved) ?? 0
        completedLessonIds = try c.decodeIfPresent([String].self, forKey: .completedLessonIds) ?? []
        motifFailed = try c.decodeIfPresent([String: Int].self, forKey: .motifFailed) ?? [:]
        motifSolved = try c.decodeIfPresent([String: Int].self, forKey: .motifSolved) ?? [:]
        customPuzzles = try c.decodeIfPresent([ChessPuzzle].self, forKey: .customPuzzles) ?? []
        gauntletCleared = try c.decodeIfPresent(Int.self, forKey: .gauntletCleared) ?? 0
        rushBest = try c.decodeIfPresent(Int.self, forKey: .rushBest) ?? 0
        bestCombo = try c.decodeIfPresent(Int.self, forKey: .bestCombo) ?? 0
        achievements = try c.decodeIfPresent([String].self, forKey: .achievements) ?? []
    }

    public var level: Int { Progression.level(forXP: xp) }
}

@MainActor
public final class ChessAppState: ObservableObject {
    public static let shared = ChessAppState()

    // Pure Gallery Window State
    @Published public var isInspectorOpen: Bool = false
    @Published public var activeTab: InspectorTab = .match
    @Published public var screen: AppScreen = .hub {
        didSet { MusicPlayer.shared.setMood(hub: screen == .hub) }
    }
    @Published public var musicEnabled: Bool = true {
        didSet {
            MusicPlayer.shared.isEnabled = musicEnabled
            UserDefaults.standard.set(musicEnabled, forKey: "atelier.music")
        }
    }
    @Published public var session: GameSession = .quickMatch
    @Published public var pieceSet: PieceSet = .chrome {
        didSet { UserDefaults.standard.set(pieceSet.rawValue, forKey: "atelier.pieceSet") }
    }
    @Published public var studyMode: Bool = false
    @Published public var moveToast: MoveToast? = nil
    @Published public var moveFX: MoveFX? = nil
    @Published public var combo: Int = 0
    @Published public var matchXP: Int = 0
    @Published public var matchResult: MatchResult? = nil
    @Published public var rush: RushState? = nil
    @Published public var bossIntro: AIPersonalityID? = nil
    private var lostQueenThisGame = false
    private var rushTimer: Timer? = nil
    private var toastTask: Task<Void, Never>? = nil
    @Published public var boardEdition: BoardEdition = .cyber {
        didSet { UserDefaults.standard.set(boardEdition.rawValue, forKey: "atelier.edition") }
    }
    @Published public var orientation: PieceColor = .white
    @Published public var showCoordinates: Bool = false {
        didSet { UserDefaults.standard.set(showCoordinates, forKey: "atelier.coords") }
    }
    @Published public var soundEnabled: Bool = true {
        didSet {
            SoundPlayer.shared.isMuted = !soundEnabled
            UserDefaults.standard.set(soundEnabled, forKey: "atelier.sound")
        }
    }
    @Published public var blindfoldMode: Bool = false

    // Active Game State
    @Published public var playMode: PlayMode = .vsAI
    @Published public var playerColor: PieceColor = .white
    @Published public var personality: AIPersonalityID = .strategist
    @Published public var timeControl: TimeControlOption = .untimed
    @Published public var position: ChessPosition = ChessPosition()
    @Published public var history: [RecordedMove] = []
    @Published public var redoStack: [RecordedMove] = []
    @Published public var viewPly: Int? = nil
    @Published public var selectedSquare: SquareCoord? = nil
    @Published public var legalTargets: [ChessMove] = []
    @Published public var lastMoveAnimation: MoveAnimationSpec? = nil
    @Published public var pendingPromotion: (from: SquareCoord, to: SquareCoord)? = nil
    @Published public var forcedOutcomeText: String? = nil
    @Published public var isAiThinking: Bool = false
    @Published public var clockWhiteSec: TimeInterval = 0
    @Published public var clockBlackSec: TimeInterval = 0

    // Engine & Coach
    @Published public var assistanceMode: AssistanceMode = .off
    @Published public var skillTier: SkillTier = .intermediate {
        didSet { UserDefaults.standard.set(skillTier.rawValue, forKey: "atelier.tier") }
    }
    @Published public var currentAnalysis: EngineAnalysis? = nil
    @Published public var coachMessages: [CoachMessage] = [
        CoachMessage(
            isUser: false,
            text: "Welcome. Play naturally on the board — open this drawer whenever you want move ideas, lessons, puzzles, or Stockfish game review.",
            engineTag: "Stockfish 19 Ready",
            theoryTag: nil,
            suggestedSan: []
        )
    ]
    @Published public var isCoachLoading: Bool = false

    // Optional external AI provider (Preferences)
    @Published public var openAIApiKey: String = "" {
        didSet { UserDefaults.standard.set(openAIApiKey, forKey: "atelier.openaiKey") }
    }
    @Published public var ollamaModel: String = "" {
        didSet { UserDefaults.standard.set(ollamaModel, forKey: "atelier.ollamaModel") }
    }

    // Puzzles / Lessons / Famous Games / Analysis Review
    @Published public var activePuzzleIndex: Int = 0
    @Published public var puzzleSolutionStep: Int = 0
    @Published public var puzzleStatus: String? = nil
    @Published public var puzzleStreak: Int = 0
    @Published public var activeLesson: CurriculumLesson? = nil
    @Published public var lessonStepIndex: Int = 0
    @Published public var lessonFeedback: String? = nil
    @Published public var reviewMoves: [GameReviewEntry] = []
    @Published public var reviewSummary: (whiteAcc: Double, blackAcc: Double)? = nil
    @Published public var isReviewRunning: Bool = false
    @Published public var reviewProgressText: String = ""

    @Published public var profile: SavedProfileData = SavedProfileData()

    public var moveInterceptor: ((ChessMove, String) -> Bool)? = nil
    private var previousAnalysis: EngineAnalysis? = nil
    private var aiTask: Task<Void, Never>? = nil
    private var evalTask: Task<Void, Never>? = nil
    private var reviewTask: Task<Void, Never>? = nil
    private var clockTimer: Timer? = nil

    public var isClockRunning: Bool { clockTimer != nil }

    private func stopClock() {
        clockTimer?.invalidate()
        clockTimer = nil
    }

    private static var dataDirectoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
        let dir = base.appendingPathComponent("AtelierChess", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private init() {
        if let ed = UserDefaults.standard.string(forKey: "atelier.edition"),
           let parsed = BoardEdition(rawValue: ed) {
            self.boardEdition = parsed
        }
        if UserDefaults.standard.object(forKey: "atelier.music") != nil {
            self.musicEnabled = UserDefaults.standard.bool(forKey: "atelier.music")
        }
        if let ps = UserDefaults.standard.string(forKey: "atelier.pieceSet"), let parsed = PieceSet(rawValue: ps) {
            self.pieceSet = parsed
        }
        self.showCoordinates = UserDefaults.standard.bool(forKey: "atelier.coords")
        if UserDefaults.standard.object(forKey: "atelier.sound") != nil {
            self.soundEnabled = UserDefaults.standard.bool(forKey: "atelier.sound")
            SoundPlayer.shared.isMuted = !self.soundEnabled
        }
        if let tier = UserDefaults.standard.string(forKey: "atelier.tier"),
           let parsed = SkillTier(rawValue: tier) {
            self.skillTier = parsed
        }
        self.openAIApiKey = UserDefaults.standard.string(forKey: "atelier.openaiKey") ?? ""
        self.ollamaModel = UserDefaults.standard.string(forKey: "atelier.ollamaModel") ?? ""

        loadProfileAndAutosave()
        scheduleLiveEvaluation()
    }

    public var displayedPosition: ChessPosition {
        if let vp = viewPly {
            if vp <= 0 { return history.first.flatMap { ChessPosition(fen: $0.fenBefore) } ?? position }
            if vp <= history.count { return ChessPosition(fen: history[vp - 1].fenAfter) ?? position }
        }
        return position
    }

    public var lastMoveSquares: (from: SquareCoord, to: SquareCoord)? {
        let idx = viewPly.map { $0 - 1 } ?? (history.count - 1)
        guard idx >= 0 && idx < history.count else { return nil }
        return (history[idx].move.from, history[idx].move.to)
    }

    public var checkedKingSquare: SquareCoord? {
        let pos = displayedPosition
        return pos.isInCheck() ? pos.findKing(pos.turn) : nil
    }

    public var detectedOpening: OpeningInfo? {
        let list = Array(history.prefix(viewPly ?? history.count)).map(\.san)
        return ChessLibrary.detectOpening(movesSan: list)
    }

    public var outcomeText: String? {
        if let f = forcedOutcomeText { return f }
        let out = position.outcome
        return out.isOver ? out.label : nil
    }

    public var bestMoveArrow: (from: SquareCoord, to: SquareCoord)? {
        guard assistanceMode == .analysis,
              let best = currentAnalysis?.bestMoveUci, best.count >= 4,
              let f = SquareCoord(algebraic: String(best.prefix(2))),
              let t = SquareCoord(algebraic: String(best.dropFirst(2).prefix(2))) else {
            return nil
        }
        return (f, t)
    }

    public func canPickUpPiece(at square: SquareCoord) -> Bool {
        guard viewPly == nil, outcomeText == nil, matchResult == nil else { return false }
        if !studyMode && playMode == .vsAI && (position.turn != playerColor || isAiThinking) && moveInterceptor == nil {
            return false
        }
        guard let p = position.piece(at: square) else { return false }
        return p.color == position.turn
    }

    public func beginDragSelection(at square: SquareCoord) {
        guard canPickUpPiece(at: square) else { return }
        selectedSquare = square
        legalTargets = position.legalMoves(from: square)
    }

    public func selectOrMove(square: SquareCoord) {
        if viewPly != nil {
            viewPly = nil
            return
        }
        if outcomeText != nil { return }
        if !studyMode && playMode == .vsAI && (position.turn != playerColor || isAiThinking) && moveInterceptor == nil {
            return
        }

        if let sel = selectedSquare {
            let matching = legalTargets.filter { $0.to == square }
            if !matching.isEmpty {
                if matching.contains(where: { $0.promotion != nil }) {
                    pendingPromotion = (sel, square)
                    return
                }
                executeMove(matching[0])
                return
            }
        }

        if let p = position.piece(at: square), p.color == position.turn {
            if selectedSquare == square {
                selectedSquare = nil
                legalTargets = []
            } else {
                selectedSquare = square
                legalTargets = position.legalMoves(from: square)
            }
        } else {
            selectedSquare = nil
            legalTargets = []
        }
    }

    public func tryDragMove(from: SquareCoord, to: SquareCoord) -> Bool {
        if viewPly != nil || outcomeText != nil { return false }
        if !studyMode && playMode == .vsAI && (position.turn != playerColor || isAiThinking) && moveInterceptor == nil {
            return false
        }
        let matching = position.legalMoves(from: from).filter { $0.to == to }
        guard !matching.isEmpty else { return false }
        if matching.contains(where: { $0.promotion != nil }) {
            pendingPromotion = (from, to)
            return false
        }
        executeMove(matching[0], animated: false)
        return true
    }

    public func completePromotion(kind: PieceKind) {
        guard let pend = pendingPromotion else { return }
        pendingPromotion = nil
        if let m = position.legalMoves(from: pend.from).first(where: { $0.to == pend.to && $0.promotion == kind }) {
            executeMove(m)
        }
    }

    public func cancelPromotion() {
        pendingPromotion = nil
    }

    public func executeMove(_ move: ChessMove, animated: Bool = true) {
        let san = position.san(for: move)

        if let interceptor = moveInterceptor {
            selectedSquare = nil
            legalTargets = []
            if !interceptor(move, san) { return }
        }

        let beforePos = position
        let beforeFen = position.fen
        let afterPos = position.applying(move)

        if case .checkmate = afterPos.outcome {
            SoundPlayer.shared.playCheck()
        } else if afterPos.isInCheck() {
            SoundPlayer.shared.playCheck()
        } else if move.isCastle {
            SoundPlayer.shared.playCastle()
        } else if move.isCapture {
            SoundPlayer.shared.playCapture()
        } else {
            SoundPlayer.shared.playMove()
        }

        if timeControl.initialSeconds > 0 && timeControl.incrementSeconds > 0 {
            if move.color == .white { clockWhiteSec += timeControl.incrementSeconds }
            else { clockBlackSec += timeControl.incrementSeconds }
        }

        let rec = RecordedMove(ply: history.count + 1, san: san, move: move, fenBefore: beforeFen, fenAfter: afterPos.fen, posBefore: beforePos, posAfter: afterPos)
        position = afterPos
        history.append(rec)
        redoStack.removeAll()
        selectedSquare = nil
        legalTargets = []
        if animated {
            let homeRank = move.color == .white ? 0 : 7
            let rFrom: SquareCoord? = move.isCastleKingside ? SquareCoord(file: 7, rank: homeRank) : (move.isCastleQueenside ? SquareCoord(file: 0, rank: homeRank) : nil)
            let rTo: SquareCoord? = move.isCastleKingside ? SquareCoord(file: 5, rank: homeRank) : (move.isCastleQueenside ? SquareCoord(file: 3, rank: homeRank) : nil)
            lastMoveAnimation = MoveAnimationSpec(from: move.from, to: move.to, rookFrom: rFrom, rookTo: rTo, id: UUID())
        }

        let isMate: Bool = { if case .checkmate = afterPos.outcome { return true }; return false }()
        moveFX = MoveFX(
            id: UUID(), to: move.to, isCapture: move.isCapture, isCheck: afterPos.isInCheck(),
            isMate: isMate, capturedColor: move.isCapture ? move.color.opposite : nil
        )
        if !studyMode, playMode == .vsAI, move.captured == .queen, move.color != playerColor {
            lostQueenThisGame = true
        }

        if studyMode {
            scheduleLiveEvaluation()
            return
        }

        startClockIfNeeded()
        scheduleLiveEvaluation(previousPosition: beforePos, playedSan: san, playedUci: move.uci)
        saveAutosave()

        if afterPos.outcome.isOver {
            recordMatchOutcome(afterPos.outcome)
        } else if playMode == .vsAI && afterPos.turn != playerColor && moveInterceptor == nil {
            triggerAIMove()
        }
    }

    public func playSanOrUci(_ input: String) -> Bool {
        let clean = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let m = position.move(uci: clean) ?? position.move(san: clean) {
            executeMove(m)
            return true
        }
        return false
    }

    private func triggerAIMove() {
        aiTask?.cancel()
        isAiThinking = true
        let targetFen = position.fen
        let pers = personality

        aiTask = Task {
            try? await Task.sleep(nanoseconds: 240_000_000)
            if Task.isCancelled { return }
            let result = await StockfishEngine.shared.computeAIMove(fen: targetFen, personality: pers)
            if Task.isCancelled { return }
            await MainActor.run {
                self.isAiThinking = false
                if self.position.fen == targetFen, let move = self.position.move(uci: result.uci) {
                    self.executeMove(move)
                }
            }
        }
    }

    private func scheduleLiveEvaluation(previousPosition: ChessPosition? = nil, playedSan: String? = nil, playedUci: String? = nil) {
        evalTask?.cancel()
        let targetFen = displayedPosition.fen
        let prevEngine = currentAnalysis
        let assist = assistanceMode
        let tier = skillTier

        evalTask = Task {
            let res = await StockfishEngine.shared.analyzePosition(fen: targetFen, movetimeMs: 480, multiPV: 3)
            if Task.isCancelled { return }
            await MainActor.run {
                self.previousAnalysis = prevEngine
                self.currentAnalysis = res

                if let prevPos = previousPosition, let san = playedSan, let uci = playedUci,
                   let prevEng = prevEngine, prevEng.fen == prevPos.fen,
                   self.playMode == .vsAI, prevPos.turn == self.playerColor, !self.studyMode {
                    self.gradePlayerMove(before: prevEng, after: res, san: san, uci: uci, mover: prevPos.turn)
                }

                // Proactive coach insight on notable mistake when assistance is enabled
                if assist != .off,
                   let prevPos = previousPosition,
                   let san = playedSan,
                   let prevEng = prevEngine,
                   prevEng.fen == prevPos.fen,
                   prevPos.turn == self.playerColor,
                   self.playMode == .vsAI {
                    let wpLoss = prevPos.turn == .white
                        ? max(0, prevEng.winProbWhite - res.winProbWhite)
                        : max(0, res.winProbWhite - prevEng.winProbWhite)
                    if wpLoss >= 16 {
                        let b = CoachEngine.buildWeakMoveBreakdown(
                            beforePos: prevPos,
                            afterPos: self.position,
                            playedSan: san,
                            beforeEngine: prevEng,
                            afterEngine: res,
                            skillTier: tier
                        )
                        self.profile.motifFailed[b.recommendedMotif.rawValue, default: 0] += 1
                        self.saveProfile()

                        let msgText = assist == .learning
                            ? "Pause on \(san): \(b.whyProblematic)\n\nQuestion: \(b.socraticQuestion)"
                            : "\(san) loses winning chances. \(b.whyProblematic) Stronger: \(b.strongerAlternatives.joined(separator: " · "))."
                        self.coachMessages.append(
                            CoachMessage(
                                isUser: false,
                                text: msgText,
                                engineTag: "Stockfish 19 · Mistake Alert",
                                theoryTag: b.recommendedMotif.displayTitle,
                                suggestedSan: assist == .analysis ? [prevEng.bestMoveSan] : []
                            )
                        )
                    }
                }
            }
        }
    }

    public func startNewGame(
        mode: PlayMode? = nil,
        color: PieceColor? = nil,
        personality: AIPersonalityID? = nil,
        tc: TimeControlOption? = nil,
        customFEN: String? = nil
    ) {
        aiTask?.cancel()
        evalTask?.cancel()
        reviewTask?.cancel()
        isReviewRunning = false
        stopClock()
        isAiThinking = false
        moveInterceptor = nil
        studyMode = false
        combo = 0
        matchXP = 0
        matchResult = nil
        moveToast = nil
        lostQueenThisGame = false
        if session != .puzzleRush { stopRush() }

        if let m = mode { self.playMode = m }
        if let c = color { self.playerColor = c }
        if let p = personality { self.personality = p }
        if let t = tc { self.timeControl = t }

        if let fen = customFEN, let customPos = ChessPosition(fen: fen) {
            self.position = customPos
        } else {
            self.position = ChessPosition()
        }

        self.history.removeAll()
        self.redoStack.removeAll()
        self.viewPly = nil
        self.selectedSquare = nil
        self.legalTargets = []
        self.forcedOutcomeText = nil
        self.orientation = self.playerColor
        self.clockWhiteSec = self.timeControl.initialSeconds
        self.clockBlackSec = self.timeControl.initialSeconds

        saveAutosave()
        scheduleLiveEvaluation()

        if self.playMode == .vsAI && self.position.turn != self.playerColor {
            triggerAIMove()
        }
    }

    public func loadStudyPosition(fen: String) {
        aiTask?.cancel()
        isAiThinking = false
        guard let pos = ChessPosition(fen: fen) else { return }
        stopClock()
        self.studyMode = true
        self.matchResult = nil
        self.position = pos
        self.history.removeAll()
        self.redoStack.removeAll()
        self.viewPly = nil
        self.selectedSquare = nil
        self.legalTargets = []
        self.forcedOutcomeText = nil
        self.orientation = pos.turn
        scheduleLiveEvaluation()
    }

    public func undoMove() {
        guard !history.isEmpty else { return }
        aiTask?.cancel()
        isAiThinking = false
        let steps = (playMode == .vsAI && history.count >= 2 && position.turn == playerColor) ? 2 : 1
        for _ in 0..<steps where !history.isEmpty {
            let last = history.removeLast()
            redoStack.insert(last, at: 0)
            position = last.posBefore
        }
        viewPly = nil
        selectedSquare = nil
        legalTargets = []
        forcedOutcomeText = nil
        saveAutosave()
        scheduleLiveEvaluation()
    }

    public func redoMove() {
        guard let next = redoStack.first else { return }
        redoStack.removeFirst()
        position = next.posAfter
        history.append(next)
        viewPly = nil
        saveAutosave()
        scheduleLiveEvaluation()
    }

    public func resignGame() {
        guard outcomeText == nil else { return }
        aiTask?.cancel()
        stopClock()
        let loser = playMode == .passAndPlay ? position.turn : playerColor
        forcedOutcomeText = "\(loser.displayName) resigned — \(loser.opposite.displayName) wins"
        recordMatchOutcome(.checkmate(winner: loser.opposite))
    }

    public func offerDraw() {
        guard outcomeText == nil, !history.isEmpty else { return }
        if playMode == .passAndPlay {
            stopClock()
            forcedOutcomeText = "Draw by mutual agreement"
            recordMatchOutcome(.stalemate)
            return
        }
        let aiAdvantage = (playerColor == .white ? -1 : 1) * (currentAnalysis?.cpWhite ?? 0)
        if aiAdvantage <= 35 && history.count >= 10 {
            stopClock()
            forcedOutcomeText = "Opponent accepted draw"
            recordMatchOutcome(.stalemate)
        } else {
            coachMessages.append(
                CoachMessage(isUser: false, text: "\(personality.shortName) declined the draw offer and plays on.", engineTag: nil, theoryTag: nil, suggestedSan: [])
            )
        }
    }

    public func askCoach(_ prompt: String) {
        let clean = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        coachMessages.append(CoachMessage(isUser: true, text: clean, engineTag: nil, theoryTag: nil, suggestedSan: []))
        isCoachLoading = true

        let lastRec = history.last
        let lastMoveTuple = lastRec.flatMap { rec -> (String, ChessPosition)? in
            ChessPosition(fen: rec.fenBefore).map { (rec.san, $0) }
        }
        let posSnap = displayedPosition
        let prevEng = previousAnalysis
        let curEng = currentAnalysis
        let open = detectedOpening
        let tier = skillTier
        let mode = assistanceMode
        let key = openAIApiKey
        let ollama = ollamaModel

        Task {
            let reply = await CoachEngine.reply(
                prompt: clean,
                pos: posSnap,
                lastMove: lastMoveTuple,
                beforeEngine: prevEng,
                currentEngine: curEng,
                opening: open,
                skillTier: tier,
                assistanceMode: mode,
                apiKey: key,
                ollamaModel: ollama
            )
            await MainActor.run {
                self.coachMessages.append(reply)
                self.isCoachLoading = false
            }
        }
    }

    public func runPGNReview(_ pgnText: String) {
        guard let parsed = ChessPosition.parsePGN(pgnText), !parsed.moves.isEmpty else { return }
        reviewTask?.cancel()
        isReviewRunning = true
        reviewMoves = []
        reviewSummary = nil
        reviewProgressText = "Preparing Stockfish 19..."

        reviewTask = Task {
            var evals: [EngineAnalysis] = []
            let firstFen = parsed.moves[0].before.fen
            var fens = [firstFen] + parsed.moves.map { $0.after.fen }
            if fens.count > 90 { fens = Array(fens.prefix(90)) }

            for (idx, f) in fens.enumerated() {
                if Task.isCancelled { return }
                await MainActor.run {
                    self.reviewProgressText = "Analyzing move \(idx)/\(fens.count - 1)..."
                }
                let res = await StockfishEngine.shared.analyzePosition(fen: f, movetimeMs: 220, multiPV: 1)
                evals.append(res)
            }
            if Task.isCancelled { return }

            var entries: [GameReviewEntry] = []
            var wAccs: [Double] = []
            var bAccs: [Double] = []
            var runningSan: [String] = []

            for i in 0..<min(parsed.moves.count, evals.count - 1) {
                let m = parsed.moves[i]
                runningSan.append(m.san)
                let before = evals[i]
                let after = evals[i + 1]
                let wpLoss = m.move.color == .white
                    ? max(0, before.winProbWhite - after.winProbWhite)
                    : max(0, after.winProbWhite - before.winProbWhite)
                let isBook = i < 8 && ChessLibrary.detectOpening(movesSan: runningSan) != nil && wpLoss <= 3.5
                let cls: MoveClassification = isBook ? .book : PositionAnalyzer.classifyMove(winProbLoss: wpLoss, isBest: before.bestMoveUci == m.move.uci)
                let acc = isBook ? 99.0 : winProbLossToAccuracy(wpLoss)

                if m.move.color == .white { wAccs.append(acc) } else { bAccs.append(acc) }
                entries.append(GameReviewEntry(
                    ply: m.ply,
                    san: m.san,
                    color: m.move.color,
                    fenBefore: m.before.fen,
                    fenAfter: m.after.fen,
                    cpWhite: after.cpWhite,
                    mateWhite: after.mateWhite,
                    winProbWhite: after.winProbWhite,
                    winProbLoss: wpLoss,
                    classification: cls,
                    accuracy: acc,
                    bestMoveSan: before.bestMoveSan.isEmpty ? m.san : before.bestMoveSan,
                    bestMoveUci: before.bestMoveUci.isEmpty ? m.move.uci : before.bestMoveUci
                ))
            }

            let wAvg = wAccs.isEmpty ? 100 : (wAccs.reduce(0, +) / Double(wAccs.count) * 10).rounded() / 10
            let bAvg = bAccs.isEmpty ? 100 : (bAccs.reduce(0, +) / Double(bAccs.count) * 10).rounded() / 10

            await MainActor.run {
                self.reviewMoves = entries
                self.reviewSummary = (wAvg, bAvg)
                self.isReviewRunning = false
                self.reviewProgressText = ""
                if let first = entries.first {
                    self.loadStudyPosition(fen: first.fenAfter)
                }
            }
        }
    }

    public func convertReviewMistakesToPuzzles() -> Int {
        let mistakes = reviewMoves.filter { $0.classification == .blunder || $0.classification == .mistake }
        var added = 0
        for m in mistakes.prefix(5) {
            let pid = "custom-\(m.ply)-\(m.bestMoveUci)"
            guard !profile.customPuzzles.contains(where: { $0.id == pid }) else { continue }
            let pz = ChessPuzzle(
                id: pid,
                title: "Your Mistake (Move \((m.ply + 1) / 2))",
                fen: m.fenBefore,
                solutionUci: [m.bestMoveUci],
                motif: "tactics",
                rating: 1200,
                hint: "Instead of \(m.san), find the stronger reply.",
                explanation: "In your game you played \(m.san). Best was \(m.bestMoveSan).",
                isCustom: true
            )
            profile.customPuzzles.insert(pz, at: 0)
            added += 1
        }
        saveProfile()
        return added
    }

    private func startClockIfNeeded() {
        guard timeControl.initialSeconds > 0, clockTimer == nil, !history.isEmpty else { return }
        clockTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.outcomeText == nil, !self.history.isEmpty else { return }
                if self.position.turn == .white {
                    self.clockWhiteSec = max(0, self.clockWhiteSec - 0.2)
                    if self.clockWhiteSec == 0 {
                        self.forcedOutcomeText = "Time out — Black wins"
                        self.recordMatchOutcome(.checkmate(winner: .black))
                    }
                } else {
                    self.clockBlackSec = max(0, self.clockBlackSec - 0.2)
                    if self.clockBlackSec == 0 {
                        self.forcedOutcomeText = "Time out — White wins"
                        self.recordMatchOutcome(.checkmate(winner: .white))
                    }
                }
            }
        }
    }

    private func recordMatchOutcome(_ out: GameOutcome) {
        stopClock()
        aiTask?.cancel()
        isAiThinking = false
        guard !studyMode, matchResult == nil else { return }
        profile.gamesPlayed += 1
        let levelBefore = profile.level
        let unlockedBefore = unlockedNames()

        var kind: MatchResult.Kind = .draw
        var headline = "DRAW"
        var detail = outcomeText ?? out.label
        var xp = matchXP
        var nextBoss: AIPersonalityID? = nil

        switch out {
        case .checkmate(let winner):
            if playMode == .vsAI {
                if winner == playerColor {
                    kind = .win
                    profile.wins += 1
                    profile.rating += 8 + max(0, (personality.elo - profile.rating) / 40)
                    xp += 60 + personality.elo / 40
                    headline = "YOU WIN!"
                    grantAchievement("first-win")
                    if lostQueenThisGame { grantAchievement("smother") }
                    if case .gauntlet(let stage) = session {
                        detail = "\(personality.shortName): “\(personality.defeatLine)”"
                        xp += 80 * (stage + 1)
                        if stage + 1 > profile.gauntletCleared { profile.gauntletCleared = stage + 1 }
                        if profile.gauntletCleared >= 3 { grantAchievement("gauntlet-3") }
                        if stage + 1 < Gauntlet.bosses.count {
                            nextBoss = Gauntlet.bosses[stage + 1]
                        } else {
                            grantAchievement("gauntlet-6")
                            headline = "CHAMPION!"
                        }
                    }
                } else {
                    kind = .loss
                    profile.losses += 1
                    profile.rating = max(400, profile.rating - 8)
                    xp += 20
                    headline = "DEFEAT"
                    if case .gauntlet = session { detail = "\(personality.shortName): “\(personality.taunt)”" }
                }
            } else {
                kind = .win
                headline = "\(winner.displayName.uppercased()) WINS"
                xp += 25
            }
        case .stalemate, .insufficientMaterial, .threefoldRepetition, .fiftyMoveRule:
            profile.draws += 1
            xp += 35
        case .ongoing:
            return
        }

        profile.xp += xp
        let levelAfter = profile.level
        if levelAfter >= 5 { grantAchievement("level-5") }
        let newUnlocks = unlockedNames().filter { !unlockedBefore.contains($0) }
        let freshAchievements = pendingAchievements
        pendingAchievements = []
        saveProfile()
        saveAutosave()

        switch kind {
        case .win: SoundPlayer.shared.playWin()
        case .loss: SoundPlayer.shared.playLose()
        default: SoundPlayer.shared.playCombo(level: 1)
        }
        if levelAfter > levelBefore { SoundPlayer.shared.playLevelUp() }

        let result = MatchResult(
            kind: kind, headline: headline, detail: detail, xpGained: xp,
            leveledUpTo: levelAfter > levelBefore ? levelAfter : nil,
            unlocked: newUnlocks, newAchievements: freshAchievements, nextBoss: nextBoss
        )
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 900_000_000)
            self.matchResult = result
        }
    }

    // MARK: - Arcade flow

    private var pendingAchievements: [String] = []

    private func grantAchievement(_ id: String) {
        guard !profile.achievements.contains(id) else { return }
        profile.achievements.append(id)
        if let a = Achievement.all.first(where: { $0.id == id }) { pendingAchievements.append(a.title) }
    }

    private func unlockedNames() -> [String] {
        let lvl = profile.level
        return BoardEdition.allCases.filter { $0.unlockLevel <= lvl }.map { "Board: \($0.title)" }
            + PieceSet.allCases.filter { $0.unlockLevel <= lvl }.map { "Pieces: \($0.title)" }
    }

    public func isUnlocked(_ edition: BoardEdition) -> Bool { edition.unlockLevel <= profile.level }
    public func isUnlocked(_ set: PieceSet) -> Bool { set.unlockLevel <= profile.level }

    public func startQuickMatch(personality p: AIPersonalityID, color: PieceColor, tc: TimeControlOption) {
        session = .quickMatch
        startNewGame(mode: .vsAI, color: color, personality: p, tc: tc)
        screen = .game
        isInspectorOpen = false
        SoundPlayer.shared.playStart()
    }

    public func startGauntlet(stage: Int) {
        let st = max(0, min(stage, Gauntlet.bosses.count - 1))
        session = .gauntlet(stage: st)
        startNewGame(mode: .vsAI, color: .white, personality: Gauntlet.bosses[st], tc: Gauntlet.timeControl)
        screen = .game
        isInspectorOpen = false
        bossIntro = Gauntlet.bosses[st]
        SoundPlayer.shared.playStart()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if self.bossIntro == Gauntlet.bosses[st] { self.bossIntro = nil }
        }
    }

    public func startPassAndPlay(tc: TimeControlOption) {
        session = .passAndPlay
        startNewGame(mode: .passAndPlay, color: .white, tc: tc)
        screen = .game
        isInspectorOpen = false
        SoundPlayer.shared.playStart()
    }

    public func startTraining(tab: InspectorTab = .learn) {
        session = .training
        startNewGame(mode: .vsAI, color: .white, tc: .untimed)
        studyMode = true
        screen = .game
        activeTab = tab
        isInspectorOpen = true
    }

    public func rematch() {
        switch session {
        case .gauntlet(let st): startGauntlet(stage: st)
        case .puzzleRush: startPuzzleRush()
        case .passAndPlay: startPassAndPlay(tc: timeControl)
        default: startQuickMatch(personality: personality, color: playerColor, tc: timeControl)
        }
    }

    public func goToHub() {
        aiTask?.cancel()
        isAiThinking = false
        stopClock()
        stopRush()
        moveInterceptor = nil
        matchResult = nil
        bossIntro = nil
        isInspectorOpen = false
        screen = .hub
    }

    // MARK: - Move grading & combos

    private func gradePlayerMove(before: EngineAnalysis, after: EngineAnalysis, san: String, uci: String, mover: PieceColor) {
        let wpLoss = mover == .white
            ? max(0, before.winProbWhite - after.winProbWhite)
            : max(0, after.winProbWhite - before.winProbWhite)
        let cls = PositionAnalyzer.classifyMove(winProbLoss: wpLoss, isBest: before.bestMoveUci == uci)
        switch cls {
        case .best, .brilliant:
            combo += 1
            matchXP += 4 + combo
        case .excellent:
            combo += 1
            matchXP += 3
        case .good, .book:
            matchXP += 1
        case .inaccuracy:
            combo = 0
        case .mistake, .blunder:
            combo = 0
        }
        if combo > profile.bestCombo { profile.bestCombo = combo }
        if combo >= 5 { grantAchievement("combo-5") }

        let toast: MoveToast?
        switch cls {
        case .best, .brilliant:
            toast = combo >= 3
                ? MoveToast(title: "COMBO ×\(combo)", subtitle: "\(san) · best move", style: .combo)
                : MoveToast(title: "BEST MOVE", subtitle: san, style: .great)
        case .excellent:
            toast = combo >= 3
                ? MoveToast(title: "COMBO ×\(combo)", subtitle: "\(san) · excellent", style: .combo)
                : MoveToast(title: "EXCELLENT", subtitle: san, style: .good)
        case .inaccuracy:
            toast = MoveToast(title: "INACCURACY", subtitle: "\(san) · best was \(before.bestMoveSan)", style: .warn)
        case .mistake:
            toast = MoveToast(title: "MISTAKE", subtitle: "\(san) · best was \(before.bestMoveSan)", style: .warn)
        case .blunder:
            toast = MoveToast(title: "BLUNDER!!", subtitle: "\(san) · best was \(before.bestMoveSan)", style: .bad)
        default:
            toast = nil
        }
        if let toast {
            showToast(toast)
            if toast.style == .combo { SoundPlayer.shared.playCombo(level: combo) }
            if toast.style == .bad { SoundPlayer.shared.playLose() }
        }
    }

    public func showToast(_ toast: MoveToast) {
        toastTask?.cancel()
        moveToast = toast
        toastTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_700_000_000)
            if Task.isCancelled { return }
            if self.moveToast?.id == toast.id { self.moveToast = nil }
        }
    }

    // MARK: - Puzzle Rush

    public var rushPool: [ChessPuzzle] { profile.customPuzzles + ChessLibrary.puzzles }

    public var currentRushPuzzle: ChessPuzzle? {
        guard let r = rush, !r.order.isEmpty else { return nil }
        return rushPool[r.order[r.cursor % r.order.count] % rushPool.count]
    }

    public func startPuzzleRush() {
        session = .puzzleRush
        startNewGame(mode: .vsAI, color: .white, tc: .untimed)
        var r = RushState()
        // Easier puzzles first, then shuffled harder ones.
        let pool = rushPool
        r.order = pool.indices.sorted { pool[$0].rating < pool[$1].rating }
        rush = r
        screen = .game
        isInspectorOpen = false
        loadRushPuzzle()
        SoundPlayer.shared.playStart()
        rushTimer?.invalidate()
        rushTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, var r = self.rush, !r.isOver else { return }
                r.timeLeft = max(0, r.timeLeft - 0.1)
                self.rush = r
                if r.timeLeft <= 0 { self.finishRush() }
            }
        }
    }

    private func loadRushPuzzle() {
        guard let pz = currentRushPuzzle else { return }
        loadStudyPosition(fen: pz.fen)
        rush?.step = 0
        moveInterceptor = { [weak self] move, _ in
            guard let self, var r = self.rush, !r.isOver, let pz = self.currentRushPuzzle else { return false }
            guard r.step < pz.solutionUci.count else { return false }
            if move.uci == pz.solutionUci[r.step] {
                let next = r.step + 1
                if next >= pz.solutionUci.count {
                    r.score += 1
                    r.cursor += 1
                    self.rush = r
                    self.profile.puzzlesSolved += 1
                    self.showToast(MoveToast(title: "SOLVED +1", subtitle: "Score \(r.score)", style: .great))
                    SoundPlayer.shared.playCombo(level: min(6, r.score))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                        guard let self, self.rush?.isOver == false else { return }
                        self.loadRushPuzzle()
                    }
                } else {
                    r.step = next + 1
                    self.rush = r
                    let reply = pz.solutionUci[next]
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                        guard let self else { return }
                        let saved = self.moveInterceptor
                        self.moveInterceptor = nil
                        _ = self.playSanOrUci(reply)
                        self.moveInterceptor = saved
                    }
                }
                return true
            } else {
                r.strikes += 1
                r.cursor += 1
                self.rush = r
                self.showToast(MoveToast(title: "STRIKE \(r.strikes)/\(RushState.maxStrikes)", subtitle: "Answer: \(pz.solutionUci[r.step])", style: .bad))
                SoundPlayer.shared.playLose()
                if r.strikes >= RushState.maxStrikes {
                    self.finishRush()
                } else {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                        guard let self, self.rush?.isOver == false else { return }
                        self.loadRushPuzzle()
                    }
                }
                return false
            }
        }
    }

    private func finishRush() {
        guard var r = rush, !r.isOver else { return }
        r.isOver = true
        rush = r
        rushTimer?.invalidate()
        rushTimer = nil
        moveInterceptor = nil
        let levelBefore = profile.level
        let isBest = r.score > profile.rushBest
        if isBest { profile.rushBest = r.score }
        if r.score >= 5 { grantAchievement("rush-5") }
        if r.score >= 12 { grantAchievement("rush-12") }
        let xp = r.score * 15
        profile.xp += xp
        if profile.level >= 5 { grantAchievement("level-5") }
        let fresh = pendingAchievements
        pendingAchievements = []
        saveProfile()
        SoundPlayer.shared.playWin()
        matchResult = MatchResult(
            kind: .rushOver,
            headline: isBest ? "NEW RECORD!" : "TIME!",
            detail: "You solved \(r.score) puzzle\(r.score == 1 ? "" : "s") · best \(profile.rushBest)",
            xpGained: xp,
            leveledUpTo: profile.level > levelBefore ? profile.level : nil,
            unlocked: [], newAchievements: fresh, nextBoss: nil
        )
    }

    private func stopRush() {
        rushTimer?.invalidate()
        rushTimer = nil
        rush = nil
    }

    /// Set by the --snapshot harness so scripted play-tests never touch the real profile/autosave.
    public static var isSandbox = false

    private func saveAutosave() {
        guard !Self.isSandbox else { return }
        let pgn = ChessPosition.formatPGN(movesSan: history.map(\.san))
        let dict: [String: String] = [
            "fen": position.fen,
            "pgn": pgn,
            "mode": playMode.rawValue,
            "playerColor": playerColor.rawValue,
            "personality": personality.rawValue,
            "finished": outcomeText == nil ? "0" : "1"
        ]
        if let data = try? JSONSerialization.data(withJSONObject: dict) {
            try? data.write(to: Self.dataDirectoryURL.appendingPathComponent("autosave.json"))
        }
    }

    public func saveProfile() {
        guard !Self.isSandbox else { return }
        if let data = try? JSONEncoder().encode(profile) {
            try? data.write(to: Self.dataDirectoryURL.appendingPathComponent("profile.json"))
        }
    }

    private func loadProfileAndAutosave() {
        let profileURL = Self.dataDirectoryURL.appendingPathComponent("profile.json")
        if let data = try? Data(contentsOf: profileURL),
           let decoded = try? JSONDecoder().decode(SavedProfileData.self, from: data) {
            self.profile = decoded
        }

        // Restore unfinished match from autosave.json on launch (unless running automated CLI tests)
        if CommandLine.arguments.contains("--self-test") || CommandLine.arguments.contains("--stress-test") || CommandLine.arguments.contains("--snapshot") {
            return
        }
        let autoURL = Self.dataDirectoryURL.appendingPathComponent("autosave.json")
        guard let autoData = try? Data(contentsOf: autoURL),
              let dict = try? JSONSerialization.jsonObject(with: autoData) as? [String: String],
              dict["finished"] == "0",
              let pgn = dict["pgn"], !pgn.isEmpty,
              let parsed = ChessPosition.parsePGN(pgn) else {
            return
        }
        if let mStr = dict["mode"], let m = PlayMode(rawValue: mStr) { self.playMode = m }
        if let cStr = dict["playerColor"], let c = PieceColor(rawValue: cStr) {
            self.playerColor = c
            self.orientation = c
        }
        if let pStr = dict["personality"], let p = AIPersonalityID(rawValue: pStr) { self.personality = p }

        var rebuilt: [RecordedMove] = []
        for item in parsed.moves {
            rebuilt.append(RecordedMove(
                ply: item.ply,
                san: item.san,
                move: item.move,
                fenBefore: item.before.fen,
                fenAfter: item.after.fen,
                posBefore: item.before,
                posAfter: item.after
            ))
        }
        if let last = rebuilt.last {
            self.history = rebuilt
            self.position = last.posAfter
        }
    }
}
