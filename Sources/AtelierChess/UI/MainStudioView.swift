import SwiftUI

public struct PhysicalBoardRepresentable: NSViewRepresentable {
    @ObservedObject var state: ChessAppState

    public func makeNSView(context: Context) -> PhysicalBoardView {
        let view = PhysicalBoardView(state: state)
        return view
    }

    public func updateNSView(_ nsView: PhysicalBoardView, context: Context) {
        nsView.state = state
        nsView.syncAnimationIfNeeded()
    }
}

public struct MainStudioView: View {
    @ObservedObject var state: ChessAppState

    private let galleryBg = Color(red: 0.957, green: 0.945, blue: 0.910) // #F4F1E8
    private let inkMuted = Color(red: 0.38, green: 0.36, blue: 0.33)

    public var body: some View {
        HStack(spacing: 0) {
            // Pure Serene Gallery Canvas
            ZStack {
                galleryBg.ignoresSafeArea()

                PhysicalBoardRepresentable(state: state)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                // Top-right single whisper-quiet drawer toggle (⌘K)
                VStack {
                    HStack {
                        Spacer()
                        if state.timeControl.initialSeconds > 0 {
                            Text("\(formatClock(state.clockBlackSec))  ·  \(formatClock(state.clockWhiteSec))")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundColor(inkMuted.opacity(0.85))
                                .padding(.trailing, 10)
                        }
                        Button {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                state.isInspectorOpen.toggle()
                            }
                        } label: {
                            Image(systemName: "sidebar.right")
                                .font(.system(size: 14, weight: .regular))
                                .foregroundColor(inkMuted)
                                .frame(width: 30, height: 30)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Toggle Studio Drawer (⌘K)")
                    }
                    .padding(.top, 10)
                    .padding(.trailing, 16)

                    Spacer()

                    // Quiet single-line outcome whisper only when game ends
                    if let outcome = state.outcomeText {
                        HStack(spacing: 12) {
                            Text(outcome)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(Color(red: 0.16, green: 0.15, blue: 0.13))
                            Button("New Match") {
                                state.startNewGame()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Color(red: 0.45, green: 0.34, blue: 0.16))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(Color(red: 0.98, green: 0.97, blue: 0.95).opacity(0.92))
                                .shadow(color: .black.opacity(0.08), radius: 8, y: 2)
                        )
                        .padding(.bottom, 16)
                    }
                }

                // Clean Pawn Promotion Sheet
                if state.pendingPromotion != nil {
                    ZStack {
                        Color.black.opacity(0.22).ignoresSafeArea()
                        VStack(spacing: 12) {
                            Text("Promote Pawn")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(Color(red: 0.15, green: 0.14, blue: 0.12))
                            HStack(spacing: 10) {
                                ForEach([PieceKind.queen, .rook, .bishop, .knight], id: \.rawValue) { kind in
                                    Button {
                                        state.completePromotion(kind: kind)
                                    } label: {
                                        Text(kind.displayName.capitalized)
                                            .font(.system(size: 12, weight: .medium))
                                            .foregroundColor(Color(red: 0.15, green: 0.14, blue: 0.12))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(Color(red: 0.94, green: 0.92, blue: 0.87))
                                            .cornerRadius(6)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Button("Cancel") {
                                state.cancelPromotion()
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11))
                            .foregroundColor(inkMuted)
                        }
                        .padding(18)
                        .background(Color(red: 0.98, green: 0.97, blue: 0.95))
                        .cornerRadius(12)
                        .shadow(color: .black.opacity(0.18), radius: 18, y: 6)
                    }
                }
            }

            // Sliding Warm Paper Side Sheet (Closed by default)
            if state.isInspectorOpen {
                Divider()
                    .overlay(Color(red: 0.87, green: 0.84, blue: 0.78))
                InspectorSheetView(state: state)
                    .frame(width: 340)
                    .transition(.move(edge: .trailing))
            }
        }
        .frame(minWidth: 740, minHeight: 680)
        .preferredColorScheme(.light)
    }

    private func formatClock(_ sec: TimeInterval) -> String {
        let total = max(0, Int(ceil(sec)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
