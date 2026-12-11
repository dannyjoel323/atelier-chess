import SwiftUI

public struct InspectorSheetView: View {
    @ObservedObject var state: ChessAppState

    @State private var coachInput = ""
    @State private var pgnInput = ""
    @State private var customFENInput = "rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1"
    @State private var customFENError: String? = nil

    // Learn & Puzzles sub-state
    @State private var learnSubTab = 0 // 0=Lessons, 1=Openings, 2=GM Games
    @State private var explorerMoves: [String] = []
    @State private var activeGame: FamousGame? = nil
    @State private var gamePly = 0
    @State private var puzzleHintVisible = false
    @State private var convertedMsg: String? = nil

    private let paperBg = Color(red: 0.07, green: 0.04, blue: 0.16).opacity(0.92)
    private let cardBg = Color.white.opacity(0.07)
    private let fieldBg = Color.white.opacity(0.12)
    private let borderCol = Color.white.opacity(0.14)
    private let inkPrimary = Color.white
    private let inkMuted = Y2K.inkMuted

    public var body: some View {
        VStack(spacing: 0) {
            // Calm segmented header
            HStack(spacing: 4) {
                ForEach(InspectorTab.allCases, id: \.rawValue) { tab in
                    Button {
                        state.activeTab = tab
                        if tab == .puzzles { loadCurrentPuzzle() }
                        if tab != .puzzles && tab != .learn { state.moveInterceptor = nil }
                    } label: {
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: state.activeTab == tab ? .semibold : .regular))
                            .foregroundColor(state.activeTab == tab ? inkPrimary : inkMuted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(state.activeTab == tab ? Color.white.opacity(0.14) : Color.clear)
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(state.activeTab == tab ? Y2K.cyan.opacity(0.7) : .clear))
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 46)
            .padding(.bottom, 10)

            Divider().overlay(borderCol)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch state.activeTab {
                    case .match: matchTab
                    case .coach: coachTab
                    case .learn: learnTab
                    case .puzzles: puzzlesTab
                    case .review: reviewTab
                    }
                }
                .padding(14)
            }
        }
        .background(paperBg)
    }

    // MARK: - 1. Match Tab

    private var matchTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Mode & Opponent
            VStack(alignment: .leading, spacing: 8) {
                Text("Game Setup")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(inkMuted)

                Picker("Mode", selection: $state.playMode) {
                    ForEach(PlayMode.allCases, id: \.rawValue) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)

                if state.playMode == .vsAI {
                    Picker("Opponent", selection: $state.personality) {
                        ForEach(AIPersonalityID.allCases) { p in
                            Text(p.displayName).tag(p)
                        }
                    }
                    .labelsHidden()
                }

                if state.playMode == .customFEN {
                    TextField("Paste FEN", text: $customFENInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 10, design: .monospaced))
                    if let err = customFENError {
                        Text(err).font(.system(size: 10)).foregroundColor(.red)
                    }
                }

                HStack {
                    Picker("Color", selection: $state.playerColor) {
                        Text("White").tag(PieceColor.white)
                        Text("Black").tag(PieceColor.black)
                    }
                    .labelsHidden()

                    Picker("Time", selection: $state.timeControl) {
                        ForEach(TimeControlOption.allCases) { tc in
                            Text(tc.rawValue).tag(tc)
                        }
                    }
                    .labelsHidden()
                }

                Button {
                    if state.playMode == .customFEN {
                        if ChessPosition(fen: customFENInput) == nil {
                            customFENError = "Invalid FEN string."
                            return
                        }
                        customFENError = nil
                        state.session = .quickMatch
                        state.startNewGame(customFEN: customFENInput)
                    } else {
                        state.session = state.playMode == .passAndPlay ? .passAndPlay : .quickMatch
                        state.startNewGame()
                    }
                } label: {
                    Text("START NEW MATCH")
                        .font(Y2K.label(12, .black))
                        .foregroundColor(Y2K.space)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Y2K.holo)
                        .cornerRadius(10)
                }
                .buttonStyle(.plain)
            }
            .padding(10)
            .background(cardBg)
            .cornerRadius(8)

            // Opening badge when known
            if let op = state.detectedOpening {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(op.eco) · \(op.name)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(inkPrimary)
                    if let v = op.variation {
                        Text(v).font(.system(size: 10)).foregroundColor(inkMuted)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(cardBg)
                .cornerRadius(6)
            }

            // Move History
            VStack(alignment: .leading, spacing: 6) {
                Text("Moves")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(inkMuted)

                if state.history.isEmpty {
                    Text("Click or drag a piece on the board to begin.")
                        .font(.system(size: 11))
                        .foregroundColor(inkMuted)
                        .padding(.vertical, 12)
                } else {
                    let pairs = stride(from: 0, to: state.history.count, by: 2).map { i in
                        (i / 2 + 1, state.history[i], i + 1 < state.history.count ? state.history[i + 1] : nil)
                    }
                    VStack(spacing: 3) {
                        ForEach(pairs, id: \.0) { num, w, b in
                            HStack(spacing: 8) {
                                Text("\(num).")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(inkMuted)
                                    .frame(width: 26, alignment: .trailing)

                                Button(w.san) {
                                    state.viewPly = w.ply == state.history.count ? nil : w.ply
                                }
                                .buttonStyle(.plain)
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundColor(inkPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)

                                if let blackMove = b {
                                    Button(blackMove.san) {
                                        state.viewPly = blackMove.ply == state.history.count ? nil : blackMove.ply
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundColor(inkPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                } else {
                                    Spacer().frame(maxWidth: .infinity)
                                }
                            }
                        }
                    }
                }
            }
            .padding(10)
            .background(cardBg)
            .cornerRadius(8)

            // Match Actions
            HStack(spacing: 6) {
                actionButton("Undo") { state.undoMove() }
                actionButton("Redo") { state.redoMove() }
                actionButton("Draw") { state.offerDraw() }
                actionButton("Resign") { state.resignGame() }
            }

            // Board Edition
            VStack(alignment: .leading, spacing: 6) {
                Text("Board Theme & Pieces")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(inkMuted)
                Picker("Edition", selection: $state.boardEdition) {
                    ForEach(BoardEdition.allCases.filter { state.isUnlocked($0) }) { ed in
                        Text(ed.title).tag(ed)
                    }
                }
                .labelsHidden()
                Picker("Pieces", selection: $state.pieceSet) {
                    ForEach(PieceSet.allCases.filter { state.isUnlocked($0) }) { set in
                        Text(set.title).tag(set)
                    }
                }
                .labelsHidden()

                HStack {
                    Toggle("Coordinates", isOn: $state.showCoordinates)
                    Spacer()
                    Toggle("Sound", isOn: $state.soundEnabled)
                }
                .font(.system(size: 11))
                .foregroundColor(inkPrimary)
            }
            .padding(10)
            .background(cardBg)
            .cornerRadius(8)
        }
    }

    // MARK: - 2. Coach Tab

    private var coachTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("Assistance", selection: $state.assistanceMode) {
                    ForEach(AssistanceMode.allCases, id: \.rawValue) { m in
                        Text(m.label).tag(m)
                    }
                }
                .labelsHidden()

                Picker("Skill", selection: $state.skillTier) {
                    ForEach(SkillTier.allCases, id: \.rawValue) { t in
                        Text(t.label).tag(t)
                    }
                }
                .labelsHidden()
            }

            if state.assistanceMode != .off, let eng = state.currentAnalysis {
                Text("Stockfish 19 (d\(eng.depth)): \(CoachEngine.formatEval(cpWhite: eng.cpWhite, mateWhite: eng.mateWhite))\(state.assistanceMode == .analysis && !eng.bestMoveSan.isEmpty ? " · Best \(eng.bestMoveSan)" : "")")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundColor(inkMuted)
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(cardBg)
                    .cornerRadius(6)
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(state.coachMessages) { msg in
                    VStack(alignment: .leading, spacing: 4) {
                        if !msg.isUser, let eng = msg.engineTag {
                            Text(eng)
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundColor(inkMuted)
                        }
                        Text(msg.text)
                            .font(.system(size: 11))
                            .foregroundColor(inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        if !msg.suggestedSan.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(msg.suggestedSan, id: \.self) { san in
                                    Button("Play \(san)") {
                                        _ = state.playSanOrUci(san)
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(fieldBg)
                                    .cornerRadius(4)
                                }
                            }
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(msg.isUser ? Color.white : cardBg)
                    .cornerRadius(8)
                }
            }

            HStack(spacing: 6) {
                actionButton("Plan") { state.askCoach("What should my plan be here?") }
                actionButton("Last Move") { state.askCoach("Explain my last move") }
                actionButton("Threats") { state.askCoach("What is my opponent threatening?") }
                actionButton("Hint") { state.askCoach("Give me a hint") }
            }

            HStack(spacing: 6) {
                TextField("Ask your coach...", text: $coachInput)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                    .onSubmit { submitCoach() }
                Button("Send") { submitCoach() }
                    .disabled(coachInput.trimmingCharacters(in: .whitespaces).isEmpty || state.isCoachLoading)
            }
        }
    }

    private func submitCoach() {
        let q = coachInput
        coachInput = ""
        state.askCoach(q)
    }

    // MARK: - 3. Learn Tab

    private var learnTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Section", selection: $learnSubTab) {
                Text("Lessons").tag(0)
                Text("Openings").tag(1)
                Text("GM Games").tag(2)
            }
            .pickerStyle(.segmented)

            if learnSubTab == 0 {
                if let lesson = state.activeLesson {
                    let step = lesson.steps[state.lessonStepIndex]
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("\(lesson.track) · Step \(state.lessonStepIndex + 1)/\(lesson.steps.count)")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(inkMuted)
                            Spacer()
                            Button("All Lessons") {
                                state.activeLesson = nil
                                state.moveInterceptor = nil
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10))
                        }
                        Text(lesson.title).font(.system(size: 13, weight: .semibold)).foregroundColor(inkPrimary)
                        Text(step.instruction).font(.system(size: 11)).foregroundColor(inkPrimary)
                        if let fb = state.lessonFeedback {
                            Text(fb).font(.system(size: 11)).foregroundColor(inkMuted)
                        }
                        HStack {
                            actionButton("Hint") { state.lessonFeedback = step.hint }
                            if state.lessonStepIndex + 1 < lesson.steps.count {
                                actionButton("Next Step") {
                                    state.lessonStepIndex += 1
                                    state.lessonFeedback = nil
                                    state.loadStudyPosition(fen: lesson.steps[state.lessonStepIndex].fen)
                                }
                            }
                        }
                    }
                    .padding(10)
                    .background(cardBg)
                    .cornerRadius(8)
                } else {
                    ForEach(ChessLibrary.lessons) { lesson in
                        Button {
                            state.activeLesson = lesson
                            state.lessonStepIndex = 0
                            state.lessonFeedback = nil
                            state.loadStudyPosition(fen: lesson.steps[0].fen)
                            state.moveInterceptor = { move, san in
                                guard let active = state.activeLesson else { return false }
                                let curStep = active.steps[state.lessonStepIndex]
                                if curStep.expectedMovesUci.contains(move.uci) {
                                    state.lessonFeedback = curStep.explanationOnSuccess
                                    if state.lessonStepIndex + 1 >= active.steps.count {
                                        if !state.profile.completedLessonIds.contains(active.id) {
                                            state.profile.completedLessonIds.append(active.id)
                                            state.profile.xp += active.xpReward
                                            state.saveProfile()
                                        }
                                    }
                                    return true
                                } else {
                                    state.lessonFeedback = "\(san) doesn't fulfill the goal — try again."
                                    return false
                                }
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(lesson.track) · +\(lesson.xpReward) XP")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundColor(inkMuted)
                                Text(lesson.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(inkPrimary)
                                Text(lesson.subtitle)
                                    .font(.system(size: 10))
                                    .foregroundColor(inkMuted)
                            }
                            .padding(9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(cardBg)
                            .cornerRadius(7)
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if learnSubTab == 1 {
                let continuations = ChessLibrary.nextContinuations(movesSan: explorerMoves)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(explorerMoves.isEmpty ? "Start Position" : explorerMoves.joined(separator: " "))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(inkPrimary)
                        Spacer()
                        Button("Reset") {
                            explorerMoves = []
                            state.loadStudyPosition(fen: ChessPosition().fen)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10))
                    }
                    if !continuations.isEmpty {
                        WrapButtons(items: continuations.map { ($0.moveSan, $0.opening.name) }) { san in
                            explorerMoves.append(san)
                            syncExplorer()
                        }
                    }
                    if let op = ChessLibrary.detectOpening(movesSan: explorerMoves) {
                        Text("\(op.eco) \(op.name): \(op.whitePlan)")
                            .font(.system(size: 11))
                            .foregroundColor(inkMuted)
                    }
                }
                .padding(10)
                .background(cardBg)
                .cornerRadius(8)

                ForEach(ChessLibrary.openings) { op in
                    Button {
                        explorerMoves = op.moves
                        syncExplorer()
                    } label: {
                        HStack {
                            Text("\(op.eco)  \(op.name)\(op.variation.map { " — \($0)" } ?? "")")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(inkPrimary)
                            Spacer()
                        }
                        .padding(8)
                        .background(cardBg)
                        .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                if let g = activeGame {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("\(g.title) (\(g.year))").font(.system(size: 12, weight: .semibold)).foregroundColor(inkPrimary)
                            Spacer()
                            Button("List") { activeGame = nil }.buttonStyle(.plain).font(.system(size: 10))
                        }
                        Text(g.players).font(.system(size: 10)).foregroundColor(inkMuted)
                        if let note = g.annotations[gamePly] {
                            Text(note).font(.system(size: 11)).foregroundColor(inkPrimary).padding(7).background(fieldBg).cornerRadius(6)
                        }
                        HStack {
                            actionButton("Prev") {
                                if gamePly > 0 { gamePly -= 1; syncFamousGame(g, ply: gamePly) }
                            }
                            Text("Ply \(gamePly)/\(g.movesSan.count)").font(.system(size: 10, design: .monospaced)).foregroundColor(inkMuted)
                            actionButton("Next") {
                                if gamePly < g.movesSan.count { gamePly += 1; syncFamousGame(g, ply: gamePly) }
                            }
                        }
                    }
                    .padding(10)
                    .background(cardBg)
                    .cornerRadius(8)
                } else {
                    ForEach(ChessLibrary.famousGames) { g in
                        Button {
                            activeGame = g
                            gamePly = 0
                            syncFamousGame(g, ply: 0)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(g.title).font(.system(size: 12, weight: .semibold)).foregroundColor(inkPrimary)
                                Text("\(g.players) · \(g.year)").font(.system(size: 10)).foregroundColor(inkMuted)
                            }
                            .padding(9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(cardBg)
                            .cornerRadius(7)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func syncExplorer() {
        var p = ChessPosition()
        for s in explorerMoves {
            if let m = p.move(san: s) { p = p.applying(m) }
        }
        state.loadStudyPosition(fen: p.fen)
    }

    private func syncFamousGame(_ g: FamousGame, ply: Int) {
        var p = ChessPosition()
        for i in 0..<min(ply, g.movesSan.count) {
            if let m = p.move(san: g.movesSan[i]) { p = p.applying(m) }
        }
        state.loadStudyPosition(fen: p.fen)
    }

    // MARK: - 4. Puzzles Tab

    private var allPuzzles: [ChessPuzzle] {
        state.profile.customPuzzles + ChessLibrary.puzzles
    }

    private var puzzlesTab: some View {
        let pool = allPuzzles
        let current = pool[state.activePuzzleIndex % pool.count]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Streak: \(state.puzzleStreak)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(inkPrimary)
                Spacer()
                Text("Rating \(current.rating)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(inkMuted)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(current.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(inkPrimary)
                Text(current.motif.replacingOccurrences(of: "-", with: " ").capitalized)
                    .font(.system(size: 10))
                    .foregroundColor(inkMuted)

                if puzzleHintVisible {
                    Text("Hint: \(current.hint)")
                        .font(.system(size: 11))
                        .foregroundColor(inkPrimary)
                        .padding(7)
                        .background(fieldBg)
                        .cornerRadius(6)
                }

                if let st = state.puzzleStatus {
                    Text(st)
                        .font(.system(size: 11))
                        .foregroundColor(inkPrimary)
                        .padding(7)
                        .background(fieldBg)
                        .cornerRadius(6)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBg)
            .cornerRadius(8)

            HStack(spacing: 6) {
                actionButton(puzzleHintVisible ? "Hide Hint" : "Hint") {
                    puzzleHintVisible.toggle()
                }
                actionButton("Retry") { loadCurrentPuzzle() }
                actionButton("Next Puzzle") {
                    state.activePuzzleIndex += 1
                    loadCurrentPuzzle()
                }
            }
        }
    }

    private func loadCurrentPuzzle() {
        let pool = allPuzzles
        let current = pool[state.activePuzzleIndex % pool.count]
        state.puzzleSolutionStep = 0
        state.puzzleStatus = nil
        puzzleHintVisible = false
        state.loadStudyPosition(fen: current.fen)
        state.moveInterceptor = { move, _ in
            guard state.puzzleSolutionStep < current.solutionUci.count else { return false }
            let expected = current.solutionUci[state.puzzleSolutionStep]
            if move.uci == expected {
                let nextStep = state.puzzleSolutionStep + 1
                if nextStep >= current.solutionUci.count {
                    state.puzzleStatus = "Solved! \(current.explanation)"
                    state.puzzleStreak += 1
                    state.profile.puzzlesSolved += 1
                    state.profile.xp += 25
                    state.saveProfile()
                } else {
                    state.puzzleSolutionStep = nextStep + 1
                    let replyUci = current.solutionUci[nextStep]
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        let saved = state.moveInterceptor
                        state.moveInterceptor = nil
                        _ = state.playSanOrUci(replyUci)
                        state.moveInterceptor = saved
                    }
                }
                return true
            } else {
                state.puzzleStatus = "Not the strongest continuation — try again."
                state.puzzleStreak = 0
                return false
            }
        }
    }

    // MARK: - 5. Review & Profile Tab

    private var reviewTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Profile")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(inkMuted)
                Text("Rating \(state.profile.rating) · \(state.profile.xp) XP · \(state.profile.puzzlesSolved) Puzzles")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundColor(inkPrimary)
                Text("W \(state.profile.wins) / L \(state.profile.losses) / D \(state.profile.draws) · \(state.profile.completedLessonIds.count) Lessons")
                    .font(.system(size: 10))
                    .foregroundColor(inkMuted)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(cardBg)
            .cornerRadius(8)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("PGN Stockfish 19 Review")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(inkMuted)
                    Spacer()
                    if !state.history.isEmpty {
                        Button("Use Current") {
                            pgnInput = ChessPosition.formatPGN(movesSan: state.history.map(\.san))
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10))
                    }
                }

                TextEditor(text: $pgnInput)
                    .font(.system(size: 10, design: .monospaced))
                    .frame(height: 68)
                    .padding(4)
                    .background(fieldBg)
                    .cornerRadius(6)

                HStack(spacing: 6) {
                    actionButton("Opera Sample") {
                        pgnInput = ChessPosition.formatPGN(movesSan: ChessLibrary.famousGames[0].movesSan, result: "1-0")
                    }
                    Button {
                        state.runPGNReview(pgnInput)
                    } label: {
                        Text(state.isReviewRunning ? state.reviewProgressText : "REVIEW GAME")
                            .font(Y2K.label(11, .black))
                            .foregroundColor(Y2K.space)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(Y2K.holo)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                    .disabled(state.isReviewRunning || pgnInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .padding(10)
            .background(cardBg)
            .cornerRadius(8)

            if let summary = state.reviewSummary {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Accuracy: White \(summary.whiteAcc, specifier: "%.1f")% · Black \(summary.blackAcc, specifier: "%.1f")%")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(inkPrimary)

                    Button("Convert Mistakes to Custom Puzzles") {
                        let count = state.convertReviewMistakesToPuzzles()
                        convertedMsg = count > 0 ? "Added \(count) puzzle(s) to Puzzles tab." : "No new mistakes found."
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Y2K.pink)

                    if let msg = convertedMsg {
                        Text(msg).font(.system(size: 10)).foregroundColor(inkMuted)
                    }

                    ForEach(state.reviewMoves) { rm in
                        Button {
                            state.loadStudyPosition(fen: rm.fenAfter)
                        } label: {
                            HStack {
                                Text("\((rm.ply + 1) / 2)\(rm.color == .white ? "." : "...") \(rm.san)")
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundColor(inkPrimary)
                                Spacer()
                                Text(rm.classification.rawValue.capitalized)
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundColor(rm.classification == .blunder ? .red : inkMuted)
                            }
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .background(cardBg)
                .cornerRadius(8)
            }
        }
    }

    private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(inkPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(cardBg)
            .cornerRadius(6)
    }
}

private struct WrapButtons: View {
    let items: [(String, String)]
    let onTap: (String) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items.prefix(4), id: \.0) { san, _ in
                Button(san) { onTap(san) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.12))
                    .cornerRadius(5)
            }
        }
    }
}
