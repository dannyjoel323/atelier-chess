import Foundation

public enum SkillTier: String, CaseIterable, Codable, Sendable {
    case beginner, intermediate, advanced

    public var label: String {
        switch self {
        case .beginner: return "Beginner"
        case .intermediate: return "Intermediate"
        case .advanced: return "Masterclass"
        }
    }
}

public enum AssistanceMode: String, CaseIterable, Codable, Sendable {
    case off, learning, analysis

    public var label: String {
        switch self {
        case .off: return "Off"
        case .learning: return "Learning (Hints)"
        case .analysis: return "Analysis (Lines)"
        }
    }
}

public struct CoachMessage: Identifiable, Sendable {
    public let id = UUID()
    public let isUser: Bool
    public let text: String
    public let engineTag: String?
    public let theoryTag: String?
    public let suggestedSan: [String]
}

public struct WeakMoveBreakdown: Sendable {
    public let whatWentWrong: String
    public let whyProblematic: String
    public let opponentResponse: String
    public let strongerAlternatives: [String]
    public let underlyingPrinciple: String
    public let futureRecognition: String
    public let socraticQuestion: String
    public let recommendedMotif: TacticalMotif
}

public enum CoachEngine {
    public static func formatEval(cpWhite: Int, mateWhite: Int?) -> String {
        if let m = mateWhite {
            return m > 0 ? "#\(m) (White mates)" : "#\(abs(m)) (Black mates)"
        }
        let pawns = Double(cpWhite) / 100.0
        return String(format: "%+.2f", pawns)
    }

    public static func buildWeakMoveBreakdown(
        beforePos: ChessPosition,
        afterPos: ChessPosition,
        playedSan: String,
        beforeEngine: EngineAnalysis,
        afterEngine: EngineAnalysis,
        skillTier: SkillTier
    ) -> WeakMoveBreakdown {
        let mover = beforePos.turn
        let opp = mover.opposite
        let report = PositionAnalyzer.analyze(afterPos, engine: afterEngine)
        let wpDrop = Int((mover == .white ? max(0, beforeEngine.winProbWhite - afterEngine.winProbWhite) : max(0, afterEngine.winProbWhite - beforeEngine.winProbWhite)).rounded())

        let whatWentWrong = "\(playedSan) drops roughly \(wpDrop)% in winning chances (evaluation shifts from \(formatEval(cpWhite: beforeEngine.cpWhite, mateWhite: beforeEngine.mateWhite)) to \(formatEval(cpWhite: afterEngine.cpWhite, mateWhite: afterEngine.mateWhite)))."

        let topMotif = report.motifs.first { $0.side == mover || $0.isCritical }
        let whyProblematic: String
        let motif: TacticalMotif

        if let mate = afterEngine.mateWhite, ((mover == .white && mate < 0) || (mover == .black && mate > 0)) {
            whyProblematic = "It leaves your king exposed to a forced checkmate in \(abs(mate)) move(s)."
            motif = .mateThreat
        } else if let m = topMotif {
            whyProblematic = m.summary
            motif = m.motif
        } else if !report.whiteCastled && mover == .white && report.phase != "endgame" {
            whyProblematic = "It leaves White's king uncastled (\(report.whiteKingStatus)), allowing \(opp.displayName) to seize active play."
            motif = .kingSafety
        } else if !report.blackCastled && mover == .black && report.phase != "endgame" {
            whyProblematic = "It leaves Black's king uncastled (\(report.blackKingStatus)) instead of completing development."
            motif = .kingSafety
        } else {
            whyProblematic = "It concedes key central control or tempo, allowing \(opp.displayName)'s pieces to coordinate freely."
            motif = report.phase == "endgame" ? .endgameTechnique : .openingPrinciple
        }

        let refLine = afterEngine.lines.first?.pvSan.prefix(4).joined(separator: " ") ?? ""
        let opponentResponse = refLine.isEmpty
            ? "\(opp.displayName) takes over the initiative cleanly."
            : "\(opp.displayName) can punish this with \(refLine)."

        let stronger = beforeEngine.lines.prefix(2).map { line in
            "\(line.bestMoveSan) (\(formatEval(cpWhite: line.cpWhite, mateWhite: line.mateWhite)))"
        }

        let principle: String
        switch (skillTier, motif) {
        case (.beginner, .hangingPiece):
            principle = "Before moving, scan whether any piece is undefended or stepping onto an attacked square."
        case (.beginner, .kingSafety):
            principle = "Castle early and keep pawns intact in front of your king."
        case (.intermediate, .fork):
            principle = "Loose undefended pieces create immediate fork targets for enemy knights and queens."
        case (.advanced, _):
            principle = "Prophylaxis first: neutralize your opponent's concrete forcing reply before pushing your own plan."
        default:
            principle = "Run the CCT checklist before committing: Checks, Captures, and Threats."
        }

        let recognition = "Next time before playing a move like \(playedSan), pause to check your opponent's forcing replies against \(topMotif?.squares.first?.algebraic ?? "your king and undefended pieces")."
        let socratic = beforeEngine.bestMoveSan.isEmpty
            ? "Which of your pieces currently needs safety or better coordination?"
            : "Looking back before \(playedSan), what piece needed safety or activation — and how does a sharper move solve it?"

        return WeakMoveBreakdown(
            whatWentWrong: whatWentWrong,
            whyProblematic: whyProblematic,
            opponentResponse: opponentResponse,
            strongerAlternatives: Array(stronger),
            underlyingPrinciple: principle,
            futureRecognition: recognition,
            socraticQuestion: socratic,
            recommendedMotif: motif
        )
    }

    public static func reply(
        prompt: String,
        pos: ChessPosition,
        lastMove: (san: String, beforePos: ChessPosition)?,
        beforeEngine: EngineAnalysis?,
        currentEngine: EngineAnalysis?,
        opening: OpeningInfo?,
        skillTier: SkillTier,
        assistanceMode: AssistanceMode,
        apiKey: String? = nil,
        ollamaModel: String? = nil
    ) async -> CoachMessage {
        let report = PositionAnalyzer.analyze(pos, engine: currentEngine)
        let engineTag = currentEngine.map {
            let bestPart = (assistanceMode == .analysis && !$0.bestMoveSan.isEmpty) ? " · Best \($0.bestMoveSan)" : ""
            return "Stockfish 19 (d\($0.depth)): \(formatEval(cpWhite: $0.cpWhite, mateWhite: $0.mateWhite))\(bestPart)"
        }
        let theoryTag = opening.map { "\($0.eco) \($0.name)" } ?? "\(report.phase.capitalized) Strategy"
        let suggested = assistanceMode == .analysis ? (currentEngine?.lines.prefix(2).compactMap { $0.pvSan.first } ?? []) : []

        let q = prompt.lowercased()
        let deterministicText: String

        if (q.contains("last move") || q.contains("wrong") || q.contains("mistake") || q.contains("blunder")),
           let lm = lastMove, let be = beforeEngine, let ce = currentEngine {
            let b = buildWeakMoveBreakdown(beforePos: lm.beforePos, afterPos: pos, playedSan: lm.san, beforeEngine: be, afterEngine: ce, skillTier: skillTier)
            if assistanceMode == .learning {
                deterministicText = "Let's review \(lm.san):\n\n• \(b.whatWentWrong)\n• \(b.whyProblematic)\n\nCoach Question: \(b.socraticQuestion)"
            } else {
                deterministicText = "Analysis of \(lm.san):\n\n1. What happened: \(b.whatWentWrong)\n2. Why risky: \(b.whyProblematic)\n3. Opponent reply: \(b.opponentResponse)\n4. Stronger: \(b.strongerAlternatives.joined(separator: " · "))\n5. Principle: \(b.underlyingPrinciple)\n6. Next time: \(b.futureRecognition)"
            }
        } else if q.contains("hint") || q.contains("clue") {
            if let bestUci = currentEngine?.bestMoveUci, bestUci.count >= 4,
               let fromSq = SquareCoord(algebraic: String(bestUci.prefix(2))),
               let piece = pos.piece(at: fromSq) {
                let isCheck = currentEngine?.bestMoveSan.contains("+") == true
                let isCap = currentEngine?.bestMoveSan.contains("x") == true
                deterministicText = "Clue (\(skillTier.label)): Focus on your \(piece.kind.displayName) on \(fromSq.algebraic)\(isCheck ? " — there is a forcing check available" : isCap ? " — look at a tactical capture" : " — look at how it improves coordination").\n\nAlso check: \(report.motifs.first?.summary ?? (report.opponentThreats.first ?? "whether all pieces are defended"))."
            } else {
                deterministicText = "Ask: which of your minor pieces or rooks is currently doing the least work, and what does your opponent threaten next?"
            }
        } else if q.contains("threat") || q.contains("danger") {
            let motifsTxt = report.motifs.isEmpty ? "No immediate hanging pieces or active forks detected." : report.motifs.map { "• \($0.summary)" }.joined(separator: "\n")
            let threatsTxt = report.opponentThreats.isEmpty ? "Position is tactically quiet." : report.opponentThreats.map { "• \($0)" }.joined(separator: "\n")
            deterministicText = "Tactical Radar (\(pos.turn.displayName) to move):\n\(motifsTxt)\n\nEngine Watch:\n\(threatsTxt)"
        } else {
            var parts: [String] = []
            if let op = opening {
                parts.append("\(op.eco) \(op.name): \(pos.turn == .white ? op.whitePlan : op.blackPlan)")
                if let trap = op.trapAlert { parts.append("Trap alert: \(trap)") }
            }
            parts.append("Center & Development: Center control White \(report.centerControl.white) vs Black \(report.centerControl.black); minor pieces developed White \(report.development.white)/4, Black \(report.development.black)/4.")
            parts.append("King Safety: White — \(report.whiteKingStatus). Black — \(report.blackKingStatus).")
            if !report.pawnStructures.isEmpty {
                parts.append("Pawn Structure: \(report.pawnStructures.joined(separator: "; ")).")
            }
            if let m = report.motifs.first {
                parts.append("Key Tactical Feature: \(m.summary)")
            }
            if assistanceMode == .analysis, let best = currentEngine?.bestMoveSan, !best.isEmpty {
                parts.append("Strongest continuation: \(best).")
            }
            deterministicText = parts.joined(separator: "\n\n")
        }

        // Optional external OpenAI or Ollama enhancement when configured in Preferences
        if let enhanced = await tryOptionalLLM(
            prompt: prompt,
            fen: pos.fen,
            groundedContext: deterministicText,
            engineTag: engineTag ?? "",
            skillTier: skillTier,
            assistanceMode: assistanceMode,
            apiKey: apiKey,
            ollamaModel: ollamaModel
        ) {
            return CoachMessage(isUser: false, text: enhanced, engineTag: engineTag, theoryTag: theoryTag, suggestedSan: suggested)
        }

        return CoachMessage(isUser: false, text: deterministicText, engineTag: engineTag, theoryTag: theoryTag, suggestedSan: suggested)
    }

    private static func tryOptionalLLM(
        prompt: String,
        fen: String,
        groundedContext: String,
        engineTag: String,
        skillTier: SkillTier,
        assistanceMode: AssistanceMode,
        apiKey: String?,
        ollamaModel: String?
    ) async -> String? {
        let cleanKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanOllama = ollamaModel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let endpoint: URL
        let model: String
        let bearer: String

        if !cleanKey.isEmpty {
            endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!
            model = "gpt-4.1-mini"
            bearer = cleanKey
        } else if !cleanOllama.isEmpty {
            endpoint = URL(string: "http://127.0.0.1:11434/v1/chat/completions")!
            model = cleanOllama
            bearer = "ollama"
        } else {
            return nil
        }

        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 12
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")

        let sys = """
        You are an insightful, calm human Grandmaster Chess Coach.
        Adapt explanations to a \(skillTier.label) player.
        Mode: \(assistanceMode.label). \(assistanceMode == .learning ? "Give Socratic guidance without spoiling the exact best move unless asked." : "Explain clearly why the engine's top move works.")
        Stay strictly consistent with the verified Stockfish analysis below.
        FEN: \(fen)
        \(engineTag)
        Verified Notes:
        \(groundedContext)
        """

        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": sys],
                ["role": "user", "content": prompt]
            ],
            "max_tokens": 360
        ]

        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        req.httpBody = data

        do {
            let (respData, _) = try await URLSession.shared.data(for: req)
            if let json = try JSONSerialization.jsonObject(with: respData) as? [String: Any],
               let choices = json["choices"] as? [[String: Any]],
               let msg = choices.first?["message"] as? [String: Any],
               let content = msg["content"] as? String,
               !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return content.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } catch {
            return nil
        }
        return nil
    }
}
