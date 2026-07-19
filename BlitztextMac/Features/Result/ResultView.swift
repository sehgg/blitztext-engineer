import SwiftUI

/// Editable result window shown after a workflow finishes. The first version of
/// the text is already on the clipboard; the user can edit, re-copy, or record a
/// follow-up dictation that extends the result.
struct ResultView: View {
    @Bindable var appState: AppState
    @State private var copied = false
    @State private var pulse = false

    private var isPromptMode: Bool {
        appState.lastResultType == .promptEngineer
    }

    private var title: String {
        isPromptMode ? "Prompt" : "Transkript"
    }

    private var headerIcon: String {
        isPromptMode ? "wand.and.stars" : "text.alignleft"
    }

    private var followUpLabel: String {
        isPromptMode ? "Ergänzung diktieren" : "Weiter diktieren"
    }

    private var processingMessage: String {
        isPromptMode ? "Prompt wird aktualisiert …" : "Wird transkribiert …"
    }

    private var isBusy: Bool {
        switch appState.followUpState {
        case .recording, .processing: return true
        case .inactive, .error: return false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: headerIcon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Spacer()
                Text("Automatisch kopiert")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            TextEditor(text: $appState.resultText)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: 160)
                .background(Color.primary.opacity(0.03), in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
                )
                .disabled(isBusy)
                .opacity(isBusy ? 0.5 : 1)

            bottomBar
        }
        .padding(16)
        .frame(minWidth: 360, minHeight: 300)
    }

    @ViewBuilder
    private var bottomBar: some View {
        switch appState.followUpState {
        case .recording:
            HStack(spacing: 10) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.red)
                    .scaleEffect(pulse ? 1.15 : 0.9)
                    .opacity(pulse ? 1 : 0.6)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                            pulse = true
                        }
                    }
                    .onDisappear { pulse = false }

                Text("Aufnahme läuft …")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    appState.stopFollowUp()
                } label: {
                    HStack(spacing: 5) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(.primary.opacity(0.7))
                            .frame(width: 9, height: 9)
                        Text("Stopp")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
            }

        case .processing:
            HStack(spacing: 8) {
                ProgressView()
                    .scaleEffect(0.7)
                    .controlSize(.small)
                Text(processingMessage)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
            }

        case .error(let message):
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                    Text(message)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                actionRow
            }

        case .inactive:
            actionRow
        }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button {
                appState.startFollowUp()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "mic.badge.plus")
                        .font(.system(size: 11, weight: .semibold))
                    Text(followUpLabel)
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(appState.canRecordFollowUp ? .blue : .secondary)
            }
            .buttonStyle(.plain)
            .disabled(!appState.canRecordFollowUp)

            Spacer()

            Button {
                appState.copyToClipboard(appState.resultText)
                withAnimation(.easeInOut(duration: 0.2)) { copied = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                    withAnimation(.easeInOut(duration: 0.2)) { copied = false }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .semibold))
                    Text(copied ? "Kopiert" : "Kopieren")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(copied ? .green : .blue)
            }
            .buttonStyle(.plain)
            .keyboardShortcut("c", modifiers: [.command, .shift])
        }
    }
}
