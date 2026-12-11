import SwiftUI

public struct PreferencesView: View {
    @ObservedObject var state: ChessAppState

    public var body: some View {
        Form {
            Section("Board & Acoustics") {
                Picker("Board Edition", selection: $state.boardEdition) {
                    ForEach(BoardEdition.allCases) { ed in
                        Text(ed.title).tag(ed)
                    }
                }
                Toggle("Show Rank & File Coordinates", isOn: $state.showCoordinates)
                Toggle("Wooden Piece Acoustic Sounds", isOn: $state.soundEnabled)
                Toggle("Blindfold Visualization Mode", isOn: $state.blindfoldMode)
            }

            Section("Personal Coach") {
                Picker("Coaching Level", selection: $state.skillTier) {
                    ForEach(SkillTier.allCases, id: \.rawValue) { tier in
                        Text(tier.label).tag(tier)
                    }
                }
                Picker("Live Assistance", selection: $state.assistanceMode) {
                    ForEach(AssistanceMode.allCases, id: \.rawValue) { m in
                        Text(m.label).tag(m)
                    }
                }
            }

            Section("Optional External LLM (Leave Blank for Built-in Offline Coach)") {
                SecureField("OpenAI API Key (optional)", text: $state.openAIApiKey)
                TextField("Local Ollama Model (e.g. llama3.2)", text: $state.ollamaModel)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 360)
    }
}
