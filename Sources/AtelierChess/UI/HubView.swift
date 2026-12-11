import SwiftUI

/// Arcade-style home screen: profile, game modes, Gauntlet ladder, style locker, achievements.
public struct HubView: View {
    @ObservedObject var state: ChessAppState

    @State private var quickOpponent: AIPersonalityID = .strategist
    @State private var quickColor: PieceColor = .white
    @State private var quickTime: TimeControlOption = .blitz5
    @State private var showQuickSetup = false
    @State private var pulse = false

    public var body: some View {
        ZStack {
            Y2KBackground()
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    header
                    profileCard
                    modeGrid
                    gauntletLadder
                    styleLocker
                    achievementsStrip
                    Text("✦ ATELIER CHESS · MILLENNIUM EDITION · STOCKFISH 19 INSIDE ✦")
                        .font(Y2K.mono(9))
                        .foregroundColor(Y2K.inkMuted.opacity(0.6))
                        .padding(.bottom, 24)
                }
                .padding(.horizontal, 32)
                .padding(.top, 34)
                .frame(maxWidth: 900)
                .frame(maxWidth: .infinity)
            }

            if showQuickSetup { quickSetupSheet }
        }
        .onAppear { pulse = true }
    }

    // MARK: Header

    private var header: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                SparkleShape().fill(Y2K.cyan).frame(width: 18, height: 18)
                    .scaleEffect(pulse ? 1.15 : 0.8)
                    .animation(.easeInOut(duration: 1.2).repeatForever(), value: pulse)
                ChromeText("ATELIER CHESS", size: 46)
                SparkleShape().fill(Y2K.pink).frame(width: 18, height: 18)
                    .scaleEffect(pulse ? 0.8 : 1.15)
                    .animation(.easeInOut(duration: 1.2).repeatForever(), value: pulse)
            }
            HStack(spacing: 14) {
                Text("M I L L E N N I U M   E D I T I O N")
                    .font(Y2K.mono(11, .bold))
                    .foregroundStyle(Y2K.holo)
                Button { state.musicEnabled.toggle() } label: {
                    Image(systemName: state.musicEnabled ? "music.note" : "speaker.slash.fill")
                }
                .buttonStyle(GhostButtonStyle())
                .help(state.musicEnabled ? "Mute music" : "Play music")
                Button { state.soundEnabled.toggle() } label: {
                    Image(systemName: state.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash")
                }
                .buttonStyle(GhostButtonStyle())
                .help("Sound effects")
            }
        }
    }

    // MARK: Profile

    private var profileCard: some View {
        let prog = Progression.progress(xp: state.profile.xp)
        return HoloPanel(glow: Y2K.cyan) {
            HStack(spacing: 16) {
                ZStack {
                    Circle().fill(Y2K.holo).frame(width: 64, height: 64)
                        .shadow(color: Y2K.pink.opacity(0.6), radius: 12)
                    Circle().fill(Y2K.space).frame(width: 54, height: 54)
                    VStack(spacing: -2) {
                        Text("LV").font(Y2K.mono(9, .bold)).foregroundColor(Y2K.inkMuted)
                        Text("\(prog.level)").font(Y2K.display(24)).foregroundStyle(Y2K.chrome)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("PLAYER ONE").font(Y2K.label(16, .black)).foregroundColor(.white)
                        Y2KTag(Progression.rank(for: prog.level), color: Y2K.lime)
                        Y2KTag("ELO \(state.profile.rating)", color: Y2K.cyan)
                    }
                    NeonBar(value: Double(prog.into) / Double(max(1, prog.needed)))
                    Text("\(prog.into) / \(prog.needed) XP to level \(prog.level + 1)")
                        .font(Y2K.mono(10)).foregroundColor(Y2K.inkMuted)
                }
                Spacer(minLength: 8)
                statBlock("W", state.profile.wins, Y2K.lime)
                statBlock("L", state.profile.losses, Y2K.pink)
                statBlock("D", state.profile.draws, Y2K.lilac)
                statBlock("🧩", state.profile.puzzlesSolved, Y2K.cyan)
            }
        }
    }

    private func statBlock(_ label: String, _ value: Int, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text("\(value)").font(Y2K.display(20)).foregroundColor(color).shadow(color: color.opacity(0.6), radius: 6)
            Text(label).font(Y2K.mono(9, .bold)).foregroundColor(Y2K.inkMuted)
        }
        .frame(minWidth: 40)
    }

    // MARK: Modes

    private var modeGrid: some View {
        let nextStage = min(state.profile.gauntletCleared, Gauntlet.bosses.count - 1)
        return VStack(spacing: 14) {
            HStack(spacing: 14) {
                ModeTile(title: "QUICK MATCH", subtitle: "Pick a rival, pick a clock, go.", symbol: "play.fill",
                         colors: (Y2K.cyan, Color(red: 0.25, green: 0.4, blue: 1.0))) {
                    showQuickSetup = true
                }
                ModeTile(title: "GAUNTLET", subtitle: "6 bosses. 1 crown. Next: \(Gauntlet.bosses[nextStage].shortName)",
                         symbol: "crown.fill", colors: (Y2K.amber, Y2K.pink), badge: "\(state.profile.gauntletCleared)/6") {
                    state.startGauntlet(stage: nextStage)
                }
            }
            HStack(spacing: 14) {
                ModeTile(title: "PUZZLE RUSH", subtitle: "3:00 on the clock · 3 strikes", symbol: "bolt.fill",
                         colors: (Y2K.lime, Color(red: 0.1, green: 0.75, blue: 0.55)), badge: "BEST \(state.profile.rushBest)") {
                    state.startPuzzleRush()
                }
                ModeTile(title: "PASS & PLAY", subtitle: "Two humans, one Mac.", symbol: "person.2.fill",
                         colors: (Y2K.lilac, Color(red: 0.55, green: 0.25, blue: 0.95))) {
                    state.startPassAndPlay(tc: .rapid10)
                }
                ModeTile(title: "TRAINING", subtitle: "Lessons, openings, GM games, review.", symbol: "graduationcap.fill",
                         colors: (Y2K.pink, Color(red: 0.6, green: 0.15, blue: 0.75))) {
                    state.startTraining()
                }
            }
        }
    }

    // MARK: Gauntlet ladder

    private var gauntletLadder: some View {
        HoloPanel {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("GAUNTLET LADDER").font(Y2K.label(13, .black)).foregroundColor(.white)
                    Spacer()
                    Text("Beat a boss to unlock the next").font(Y2K.mono(10)).foregroundColor(Y2K.inkMuted)
                }
                HStack(spacing: 0) {
                    ForEach(Array(Gauntlet.bosses.enumerated()), id: \.offset) { idx, boss in
                        let cleared = idx < state.profile.gauntletCleared
                        let unlocked = idx <= state.profile.gauntletCleared
                        Button {
                            if unlocked { state.startGauntlet(stage: idx) }
                        } label: {
                            VStack(spacing: 6) {
                                ZStack(alignment: .topTrailing) {
                                    AvatarBadge(symbol: unlocked ? boss.symbol : "lock.fill",
                                                colors: unlocked ? boss.accent : (Color.gray, Color.gray.opacity(0.5)), size: 50)
                                        .saturation(unlocked ? 1 : 0)
                                    if cleared {
                                        Image(systemName: "checkmark.seal.fill")
                                            .foregroundColor(Y2K.lime)
                                            .background(Circle().fill(Y2K.space))
                                            .offset(x: 4, y: -4)
                                    }
                                }
                                Text(boss.shortName.uppercased()).font(Y2K.label(10, .heavy)).foregroundColor(.white)
                                Text(verbatim: String(boss.elo)).font(Y2K.mono(9)).foregroundColor(Y2K.inkMuted)
                            }
                            .frame(maxWidth: .infinity)
                            .opacity(unlocked ? 1 : 0.5)
                        }
                        .buttonStyle(.plain)
                        .help(unlocked ? "\(boss.bossTitle): \(boss.taunt)" : "Locked")
                        if idx < Gauntlet.bosses.count - 1 {
                            Rectangle()
                                .fill(cleared ? AnyShapeStyle(Y2K.holo) : AnyShapeStyle(Color.white.opacity(0.15)))
                                .frame(width: 18, height: 2)
                                .offset(y: -16)
                        }
                    }
                }
            }
        }
    }

    // MARK: Style locker

    private var styleLocker: some View {
        HoloPanel {
            VStack(alignment: .leading, spacing: 12) {
                Text("STYLE LOCKER").font(Y2K.label(13, .black)).foregroundColor(.white)
                HStack(spacing: 10) {
                    ForEach(BoardEdition.allCases) { ed in
                        let unlocked = state.isUnlocked(ed)
                        Button {
                            if unlocked { state.boardEdition = ed }
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    BoardSwatch(colors: ed.swatch)
                                        .frame(width: 56, height: 56)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    if !unlocked {
                                        RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.55))
                                        VStack(spacing: 2) {
                                            Image(systemName: "lock.fill").foregroundColor(.white)
                                            Text("LV \(ed.unlockLevel)").font(Y2K.mono(9, .bold)).foregroundColor(.white)
                                        }
                                    }
                                }
                                .frame(width: 56, height: 56)
                                .overlay(RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(state.boardEdition == ed ? Y2K.cyan : Color.white.opacity(0.2),
                                                  lineWidth: state.boardEdition == ed ? 3 : 1))
                                .shadow(color: state.boardEdition == ed ? Y2K.cyan.opacity(0.8) : .clear, radius: 8)
                                Text(ed.title.uppercased()).font(Y2K.label(9, .heavy)).foregroundColor(.white).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Divider().frame(height: 70).overlay(Color.white.opacity(0.2)).padding(.horizontal, 4)
                    ForEach(PieceSet.allCases) { set in
                        let unlocked = state.isUnlocked(set)
                        Button {
                            if unlocked { state.pieceSet = set }
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.06))
                                    HStack(spacing: -10) {
                                        pieceIcon(ChessPiece(color: .white, kind: .queen), set: set)
                                        pieceIcon(ChessPiece(color: .black, kind: .knight), set: set)
                                    }
                                    if !unlocked {
                                        RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.6))
                                        VStack(spacing: 2) {
                                            Image(systemName: "lock.fill").foregroundColor(.white)
                                            Text("LV \(set.unlockLevel)").font(Y2K.mono(9, .bold)).foregroundColor(.white)
                                        }
                                    }
                                }
                                .frame(width: 80, height: 56)
                                .overlay(RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(state.pieceSet == set ? Y2K.pink : Color.white.opacity(0.2),
                                                  lineWidth: state.pieceSet == set ? 3 : 1))
                                .shadow(color: state.pieceSet == set ? Y2K.pink.opacity(0.8) : .clear, radius: 8)
                                Text(set == .chrome ? "CHROME" : "HOLO").font(Y2K.label(9, .heavy)).foregroundColor(.white)
                            }
                        }
                        .buttonStyle(.plain)
                        .help(set.title)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func pieceIcon(_ piece: ChessPiece, set: PieceSet) -> some View {
        if let img = PieceSprites.shared.icon(for: piece, set: set) {
            Image(nsImage: img).resizable().scaledToFit().frame(height: 46)
        } else {
            Image(systemName: "questionmark").foregroundColor(.white)
        }
    }

    // MARK: Achievements

    private var achievementsStrip: some View {
        HoloPanel {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("ACHIEVEMENTS").font(Y2K.label(13, .black)).foregroundColor(.white)
                    Spacer()
                    Text("\(state.profile.achievements.count)/\(Achievement.all.count)").font(Y2K.mono(10, .bold)).foregroundColor(Y2K.inkMuted)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                    ForEach(Achievement.all) { a in
                        let got = state.profile.achievements.contains(a.id)
                        HStack(spacing: 8) {
                            Image(systemName: a.symbol)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(got ? Y2K.space : Y2K.inkMuted)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(got ? AnyShapeStyle(Y2K.holo) : AnyShapeStyle(Color.white.opacity(0.08))))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(a.title).font(Y2K.label(10, .heavy)).foregroundColor(got ? .white : Y2K.inkMuted)
                                Text(a.detail).font(.system(size: 9)).foregroundColor(Y2K.inkMuted.opacity(0.8)).lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }
                        .opacity(got ? 1 : 0.6)
                    }
                }
            }
        }
    }

    // MARK: Quick match sheet

    private var quickSetupSheet: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { showQuickSetup = false }
            HoloPanel(padding: 22, glow: Y2K.pink) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        ChromeText("QUICK MATCH", size: 24)
                        Spacer()
                        Button { showQuickSetup = false } label: { Image(systemName: "xmark") }
                            .buttonStyle(GhostButtonStyle())
                    }
                    Text("CHOOSE YOUR RIVAL").font(Y2K.mono(10, .bold)).foregroundColor(Y2K.inkMuted)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(Gauntlet.bosses) { p in
                            Button { quickOpponent = p } label: {
                                HStack(spacing: 10) {
                                    AvatarBadge(symbol: p.symbol, colors: p.accent, size: 34)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(p.shortName).font(Y2K.label(12, .heavy)).foregroundColor(.white)
                                        Text(verbatim: "\(p.elo) · \(p.bossTitle.capitalized)").font(Y2K.mono(9)).foregroundColor(Y2K.inkMuted)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 12).fill(quickOpponent == p ? Color.white.opacity(0.16) : Color.white.opacity(0.04)))
                                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(quickOpponent == p ? Y2K.cyan : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 18) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("PLAY AS").font(Y2K.mono(10, .bold)).foregroundColor(Y2K.inkMuted)
                            Picker("", selection: $quickColor) {
                                Text("White").tag(PieceColor.white)
                                Text("Black").tag(PieceColor.black)
                            }.pickerStyle(.segmented).labelsHidden().frame(width: 160)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("CLOCK").font(Y2K.mono(10, .bold)).foregroundColor(Y2K.inkMuted)
                            Picker("", selection: $quickTime) {
                                ForEach(TimeControlOption.allCases) { Text($0.rawValue).tag($0) }
                            }.labelsHidden().frame(width: 140)
                        }
                        Spacer()
                        Button("START ▶") {
                            showQuickSetup = false
                            state.startQuickMatch(personality: quickOpponent, color: quickColor, tc: quickTime)
                        }
                        .buttonStyle(GlossyButtonStyle(tint: Y2K.pink))
                        .keyboardShortcut(.defaultAction)
                    }
                }
                .frame(width: 560)
            }
        }
        .transition(.opacity)
    }
}

// MARK: - Pieces

private struct ModeTile: View {
    let title: String
    let subtitle: String
    let symbol: String
    let colors: (Color, Color)
    var badge: String? = nil
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: symbol)
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundColor(.white)
                        .frame(width: 46, height: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(LinearGradient(colors: [colors.0, colors.1], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .overlay(RoundedRectangle(cornerRadius: 14).fill(
                                    LinearGradient(colors: [Color.white.opacity(0.6), .clear], startPoint: .top, endPoint: .center)))
                        )
                        .shadow(color: colors.1.opacity(0.7), radius: 10)
                    Text(title).font(Y2K.label(17, .black)).foregroundColor(.white)
                    Text(subtitle).font(.system(size: 11, weight: .medium)).foregroundColor(Y2K.inkMuted).lineLimit(2)
                }
                .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
                .padding(16)
                if let badge {
                    Y2KTag(badge, color: colors.0).padding(12)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(LinearGradient(colors: [colors.0.opacity(hover ? 0.30 : 0.18), colors.1.opacity(hover ? 0.22 : 0.10)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            )
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(LinearGradient(colors: [colors.0, colors.1.opacity(0.3)], startPoint: .topLeading, endPoint: .bottomTrailing),
                              lineWidth: hover ? 2 : 1.2))
            .shadow(color: colors.0.opacity(hover ? 0.5 : 0.15), radius: hover ? 18 : 8)
            .scaleEffect(hover ? 1.02 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.65), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

private struct BoardSwatch: View {
    let colors: (Color, Color)
    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 4
            for r in 0..<4 {
                for c in 0..<4 {
                    ctx.fill(Path(CGRect(x: CGFloat(c) * s, y: CGFloat(r) * s, width: s, height: s)),
                             with: .color((r + c) % 2 == 0 ? colors.0 : colors.1))
                }
            }
        }
    }
}
