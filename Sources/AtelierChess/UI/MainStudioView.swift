import SwiftUI

public struct PhysicalBoardRepresentable: NSViewRepresentable {
    @ObservedObject var state: ChessAppState

    public func makeNSView(context: Context) -> PhysicalBoardView {
        PhysicalBoardView(state: state)
    }

    public func updateNSView(_ nsView: PhysicalBoardView, context: Context) {
        nsView.state = state
        nsView.syncAnimationIfNeeded()
    }
}

/// Root view: arcade hub or the game screen.
public struct MainStudioView: View {
    @ObservedObject var state: ChessAppState

    public var body: some View {
        ZStack {
            switch state.screen {
            case .hub:
                HubView(state: state).transition(.opacity)
            case .game:
                GameScreenView(state: state).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: state.screen)
        .frame(minWidth: 900, minHeight: 760)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Game screen

public struct GameScreenView: View {
    @ObservedObject var state: ChessAppState

    public var body: some View {
        ZStack {
            Y2KBackground(intensity: 0.55)
            HStack(spacing: 0) {
                VStack(spacing: 10) {
                    topBar
                    HStack(alignment: .center, spacing: 14) {
                        if state.session != .puzzleRush { EvalBar(state: state).frame(width: 14) }
                        VStack(spacing: 8) {
                            if state.session == .puzzleRush {
                                RushHUD(state: state)
                            } else {
                                PlayerCard(state: state, color: state.orientation.opposite)
                            }
                            PhysicalBoardRepresentable(state: state)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            if state.session != .puzzleRush {
                                PlayerCard(state: state, color: state.orientation)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 14)
                }

                if state.isInspectorOpen {
                    InspectorSheetView(state: state)
                        .frame(width: 350)
                        .transition(.move(edge: .trailing))
                }
            }

            // Move-quality / combo toast
            VStack {
                if let toast = state.moveToast {
                    ToastView(toast: toast)
                        .id(toast.id)
                        .transition(.asymmetric(insertion: .scale(scale: 0.4).combined(with: .opacity), removal: .opacity))
                        .padding(.top, 70)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .padding(.trailing, state.isInspectorOpen ? 350 : 0)
            .animation(.spring(response: 0.35, dampingFraction: 0.55), value: state.moveToast?.id)
            .allowsHitTesting(false)

            if state.pendingPromotion != nil { PromotionPicker(state: state) }
            if let boss = state.bossIntro { BossIntroView(boss: boss).onTapGesture { state.bossIntro = nil } }
            if let result = state.matchResult { ResultOverlay(state: state, result: result) }
        }
        .animation(.easeInOut(duration: 0.22), value: state.isInspectorOpen)
        .animation(.easeInOut(duration: 0.3), value: state.bossIntro)
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button { state.goToHub() } label: { Label("HUB", systemImage: "chevron.left") }
                .buttonStyle(GhostButtonStyle())
                .padding(.leading, 74) // clear the traffic lights
            Text(state.session.title)
                .font(Y2K.label(13, .black))
                .tracking(1.5)
                .foregroundStyle(Y2K.holo)
            if let op = state.detectedOpening, state.session != .puzzleRush {
                Text("\(op.eco) · \(op.name)").font(Y2K.mono(10)).foregroundColor(Y2K.inkMuted).lineLimit(1)
            }
            Spacer()
            if state.combo >= 2 {
                Text("COMBO ×\(state.combo)")
                    .font(Y2K.label(11, .black))
                    .foregroundColor(Y2K.space)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(Y2K.holo))
                    .shadow(color: Y2K.pink.opacity(0.8), radius: 8)
            }
            if state.session != .puzzleRush && state.session != .training {
                Button { state.undoMove() } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(GhostButtonStyle()).help("Undo (⌘Z)")
                Button { state.offerDraw() } label: { Text("½") }
                    .buttonStyle(GhostButtonStyle()).help("Offer draw")
                Button { state.resignGame() } label: { Image(systemName: "flag.fill") }
                    .buttonStyle(GhostButtonStyle()).help("Resign")
            }
            Button { state.orientation = state.orientation.opposite } label: { Image(systemName: "arrow.up.arrow.down") }
                .buttonStyle(GhostButtonStyle()).help("Flip board (⌘F)")
            Button {
                withAnimation { state.isInspectorOpen.toggle() }
            } label: { Image(systemName: "sidebar.right") }
                .buttonStyle(GhostButtonStyle()).help("Coach, lessons & review (⌘K)")
        }
        .padding(.top, 10)
        .padding(.trailing, 16)
        .frame(height: 44)
    }
}

// MARK: - HUD pieces

private struct PlayerCard: View {
    @ObservedObject var state: ChessAppState
    let color: PieceColor

    private var isAI: Bool { state.playMode == .vsAI && color != state.playerColor && state.session != .training }

    var body: some View {
        let active = state.position.turn == color && state.outcomeText == nil
        HStack(spacing: 12) {
            if isAI {
                AvatarBadge(symbol: state.personality.symbol, colors: state.personality.accent, size: 38)
            } else {
                AvatarBadge(symbol: "person.fill", colors: color == .white ? (Y2K.cyan, Y2K.lilac) : (Y2K.pink, Color.purple), size: 38)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(name).font(Y2K.label(14, .black)).foregroundColor(.white)
                    if isAI { Y2KTag("\(state.personality.elo)", color: state.personality.accent.0) }
                    else if state.playMode == .vsAI { Y2KTag("LV \(state.profile.level)", color: Y2K.lime) }
                    if isAI && state.isAiThinking { ThinkingDots() }
                }
                CapturedRow(state: state, capturer: color)
            }
            Spacer()
            if state.timeControl.initialSeconds > 0 {
                let secs = color == .white ? state.clockWhiteSec : state.clockBlackSec
                Text(formatClock(secs))
                    .font(Y2K.mono(20, .bold))
                    .foregroundColor(active ? Y2K.space : .white)
                    .padding(.horizontal, 14).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 10).fill(active ? AnyShapeStyle(secs < 20 ? AnyShapeStyle(Y2K.danger) : AnyShapeStyle(Y2K.cyan)) : AnyShapeStyle(Color.white.opacity(0.08))))
                    .shadow(color: active ? Y2K.cyan.opacity(0.7) : .clear, radius: 8)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(active ? 0.10 : 0.05)))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(active ? AnyShapeStyle(Y2K.holo) : AnyShapeStyle(Color.white.opacity(0.1)), lineWidth: active ? 1.5 : 1))
        .frame(maxWidth: 760)
    }

    private var name: String {
        if isAI { return state.personality.shortName.uppercased() }
        if state.playMode == .passAndPlay || state.session == .training { return color == .white ? "WHITE" : "BLACK" }
        return "YOU"
    }

    private func formatClock(_ sec: TimeInterval) -> String {
        let total = max(0, Int(ceil(sec)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

private struct CapturedRow: View {
    @ObservedObject var state: ChessAppState
    let capturer: PieceColor

    var body: some View {
        let (captured, diff) = computeCaptured()
        let groups = [PieceKind.queen, .rook, .bishop, .knight, .pawn].compactMap { k -> (PieceKind, Int)? in
            let n = captured.filter { $0 == k }.count
            return n > 0 ? (k, n) : nil
        }
        HStack(spacing: 6) {
            ForEach(groups, id: \.0.rawValue) { kind, n in
                HStack(spacing: 1) {
                    if let img = PieceSprites.shared.icon(for: ChessPiece(color: capturer.opposite, kind: kind), set: state.pieceSet) {
                        Image(nsImage: img).resizable().scaledToFit().frame(height: 18)
                    }
                    if n > 1 { Text("×\(n)").font(Y2K.mono(9, .bold)).foregroundColor(Y2K.inkMuted) }
                }
            }
            if diff > 0 {
                Text("+\(diff)").font(Y2K.mono(10, .bold)).foregroundColor(Y2K.lime).padding(.leading, 4)
            }
            if groups.isEmpty { Text(" ").font(.system(size: 10)) }
        }
        .frame(height: 18)
    }

    private func computeCaptured() -> ([PieceKind], Int) {
        let pos = state.displayedPosition
        let start: [PieceKind: Int] = [.queen: 1, .rook: 2, .bishop: 2, .knight: 2, .pawn: 8]
        var counts: [PieceColor: [PieceKind: Int]] = [.white: [:], .black: [:]]
        var material: [PieceColor: Int] = [.white: 0, .black: 0]
        for p in pos.squares.compactMap({ $0 }) {
            counts[p.color, default: [:]][p.kind, default: 0] += 1
            material[p.color, default: 0] += p.kind.pointValue
        }
        var out: [PieceKind] = []
        for kind in [PieceKind.queen, .rook, .bishop, .knight, .pawn] {
            let missing = max(0, (start[kind] ?? 0) - (counts[capturer.opposite]?[kind] ?? 0))
            out += Array(repeating: kind, count: missing)
        }
        return (out, (material[capturer] ?? 0) - (material[capturer.opposite] ?? 0))
    }
}

private struct ThinkingDots: View {
    @State private var on = false
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3) { i in
                Circle().fill(Y2K.cyan).frame(width: 5, height: 5)
                    .opacity(on ? 1 : 0.25)
                    .animation(.easeInOut(duration: 0.45).repeatForever().delay(Double(i) * 0.15), value: on)
            }
        }
        .onAppear { on = true }
    }
}

private struct EvalBar: View {
    @ObservedObject var state: ChessAppState
    var body: some View {
        GeometryReader { geo in
            let wp = (state.currentAnalysis?.winProbWhite ?? 50) / 100
            let bottomIsWhite = state.orientation == .white
            let bottomShare = CGFloat(bottomIsWhite ? wp : 1 - wp)
            ZStack(alignment: .bottom) {
                Capsule().fill(Color(red: 0.25, green: 0.08, blue: 0.45))
                Capsule()
                    .fill(LinearGradient(colors: [Color.white, Y2K.cyan], startPoint: .bottom, endPoint: .top))
                    .frame(height: max(6, geo.size.height * (bottomIsWhite ? bottomShare : 1 - bottomShare)))
                    .frame(maxHeight: .infinity, alignment: bottomIsWhite ? .bottom : .top)
            }
            .overlay(Capsule().strokeBorder(Y2K.holo, lineWidth: 1))
            .shadow(color: Y2K.cyan.opacity(0.5), radius: 6)
            .animation(.spring(response: 0.6, dampingFraction: 0.8), value: wp)
        }
        .padding(.vertical, 70)
        .help(state.currentAnalysis.map { CoachEngine.formatEval(cpWhite: $0.cpWhite, mateWhite: $0.mateWhite) } ?? "Evaluating…")
    }
}

private struct RushHUD: View {
    @ObservedObject var state: ChessAppState
    var body: some View {
        let r = state.rush ?? RushState()
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text("TIME").font(Y2K.mono(9, .bold)).foregroundColor(Y2K.inkMuted)
                Text(String(format: "%d:%02d", Int(r.timeLeft) / 60, Int(r.timeLeft) % 60))
                    .font(Y2K.mono(26, .bold))
                    .foregroundColor(r.timeLeft < 20 ? Y2K.danger : Y2K.cyan)
                    .shadow(color: Y2K.cyan.opacity(0.6), radius: 6)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("SCORE").font(Y2K.mono(9, .bold)).foregroundColor(Y2K.inkMuted)
                Text("\(r.score)").font(Y2K.display(28)).foregroundStyle(Y2K.chrome)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("STRIKES").font(Y2K.mono(9, .bold)).foregroundColor(Y2K.inkMuted)
                HStack(spacing: 6) {
                    ForEach(0..<RushState.maxStrikes, id: \.self) { i in
                        Image(systemName: i < r.strikes ? "xmark.circle.fill" : "circle")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(i < r.strikes ? Y2K.danger : Color.white.opacity(0.3))
                    }
                }
            }
            Spacer()
            if let pz = state.currentRushPuzzle {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(state.position.turn == .white ? "WHITE" : "BLACK") TO MOVE").font(Y2K.label(13, .black)).foregroundColor(.white)
                    Text("\(pz.motif.replacingOccurrences(of: "-", with: " ").uppercased()) · \(pz.rating)")
                        .font(Y2K.mono(10)).foregroundColor(Y2K.inkMuted)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Y2K.holo, lineWidth: 1.2))
        .frame(maxWidth: 760)
    }
}

private struct ToastView: View {
    let toast: MoveToast
    var body: some View {
        let colors: [Color] = {
            switch toast.style {
            case .great: return [Y2K.lime, Y2K.cyan]
            case .good: return [Y2K.cyan, Y2K.lilac]
            case .warn: return [Y2K.amber, Color.orange]
            case .bad: return [Y2K.danger, Y2K.pink]
            case .combo: return [Y2K.pink, Y2K.cyan, Y2K.lime]
            case .info: return [Y2K.lilac, Y2K.cyan]
            }
        }()
        VStack(spacing: 2) {
            Text(toast.title)
                .font(Y2K.display(30))
                .tracking(1.5)
                .foregroundStyle(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                .shadow(color: colors[0].opacity(0.9), radius: 14)
                .shadow(color: .black.opacity(0.6), radius: 0, x: 0, y: 3)
            if let sub = toast.subtitle {
                Text(sub).font(Y2K.mono(12, .bold)).foregroundColor(.white)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
            }
        }
    }
}

private struct PromotionPicker: View {
    @ObservedObject var state: ChessAppState
    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            HoloPanel(padding: 20, glow: Y2K.cyan) {
                VStack(spacing: 14) {
                    ChromeText("PROMOTE!", size: 24)
                    HStack(spacing: 14) {
                        ForEach([PieceKind.queen, .rook, .bishop, .knight], id: \.rawValue) { kind in
                            Button { state.completePromotion(kind: kind) } label: {
                                VStack(spacing: 4) {
                                    if let img = PieceSprites.shared.icon(for: ChessPiece(color: state.position.turn, kind: kind), set: state.pieceSet) {
                                        Image(nsImage: img).resizable().scaledToFit().frame(height: 64)
                                    }
                                    Text(kind.displayName.uppercased()).font(Y2K.label(10, .heavy)).foregroundColor(.white)
                                }
                                .frame(width: 80, height: 96)
                                .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.08)))
                                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.white.opacity(0.25)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Button("Cancel") { state.cancelPromotion() }.buttonStyle(GhostButtonStyle())
                }
            }
        }
    }
}

private struct BossIntroView: View {
    let boss: AIPersonalityID
    @State private var appear = false
    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("⚠ BOSS INCOMING ⚠").font(Y2K.mono(13, .bold)).foregroundColor(Y2K.danger)
                AvatarBadge(symbol: boss.symbol, colors: boss.accent, size: 110)
                    .scaleEffect(appear ? 1 : 0.3)
                    .rotationEffect(.degrees(appear ? 0 : -40))
                ChromeText(boss.shortName.uppercased(), size: 52)
                Text(boss.bossTitle).font(Y2K.label(16, .black)).tracking(4)
                    .foregroundStyle(LinearGradient(colors: [boss.accent.0, boss.accent.1], startPoint: .leading, endPoint: .trailing))
                Text("“\(boss.taunt)”").font(.system(size: 15, weight: .medium, design: .serif)).italic().foregroundColor(.white)
                Text(verbatim: "ELO \(boss.elo) · 10 + 0").font(Y2K.mono(11)).foregroundColor(Y2K.inkMuted)
            }
            .opacity(appear ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.55, dampingFraction: 0.6)) { appear = true } }
    }
}

private struct ResultOverlay: View {
    @ObservedObject var state: ChessAppState
    let result: MatchResult
    @State private var appear = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            HoloPanel(padding: 28, glow: glow) {
                VStack(spacing: 14) {
                    ChromeText(result.headline, size: 54)
                        .scaleEffect(appear ? 1 : 0.4)
                    Text(result.detail)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                    HStack(spacing: 10) {
                        Y2KTag("+\(result.xpGained) XP", color: Y2K.lime)
                        if let lvl = result.leveledUpTo { Y2KTag("LEVEL UP → \(lvl)", color: Y2K.pink) }
                        if state.combo > 0 || state.profile.bestCombo > 0, result.kind != .rushOver {
                            Y2KTag("BEST COMBO \(state.profile.bestCombo)", color: Y2K.cyan)
                        }
                    }
                    ForEach(result.unlocked, id: \.self) { u in
                        Label("UNLOCKED · \(u)", systemImage: "lock.open.fill").font(Y2K.label(12, .heavy)).foregroundColor(Y2K.lime)
                    }
                    ForEach(result.newAchievements, id: \.self) { a in
                        Label("ACHIEVEMENT · \(a)", systemImage: "star.fill").font(Y2K.label(12, .heavy)).foregroundColor(Y2K.amber)
                    }
                    HStack(spacing: 12) {
                        if let next = result.nextBoss, case .gauntlet(let st) = state.session {
                            Button("NEXT BOSS: \(next.shortName.uppercased()) ▶") { state.startGauntlet(stage: st + 1) }
                                .buttonStyle(GlossyButtonStyle(tint: Y2K.pink))
                        }
                        Button(result.kind == .win && result.nextBoss == nil ? "PLAY AGAIN" : (result.kind == .rushOver ? "RUN IT BACK" : "REMATCH")) {
                            state.rematch()
                        }
                        .buttonStyle(GlossyButtonStyle(tint: Y2K.cyan, fg: Y2K.space))
                        if state.session != .puzzleRush && !state.history.isEmpty {
                            Button("REVIEW") {
                                state.matchResult = nil
                                state.activeTab = .review
                                state.isInspectorOpen = true
                            }
                            .buttonStyle(GhostButtonStyle())
                        }
                        Button("HUB") { state.goToHub() }.buttonStyle(GhostButtonStyle())
                    }
                    .padding(.top, 6)
                }
            }
            .scaleEffect(appear ? 1 : 0.85)
            .opacity(appear ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { appear = true } }
    }

    private var glow: Color {
        switch result.kind {
        case .win: return Y2K.lime
        case .loss: return Y2K.danger
        case .draw: return Y2K.lilac
        case .rushOver: return Y2K.cyan
        }
    }
}
