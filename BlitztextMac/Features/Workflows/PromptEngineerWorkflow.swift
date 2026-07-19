import Foundation
import AppKit
import Observation

@Observable
@MainActor
final class PromptEngineerWorkflow: Workflow {
    let type = WorkflowType.promptEngineer
    var phase: WorkflowPhase = .idle {
        didSet { onPhaseChange?(phase) }
    }
    var onOutput: WorkflowOutputHandler?
    var onPhaseChange: WorkflowPhaseChangeHandler?

    private let recorder = AudioRecorder()
    private let settings: PromptEngineerSettings
    private let customTerms: [String]
    private let language: String
    /// When set, a follow-up dictation is merged into this existing prompt instead
    /// of producing a fresh structure.
    private let existingPrompt: String?
    private var processingTask: Task<Void, Never>?

    init(
        settings: PromptEngineerSettings,
        customTerms: [String] = [],
        language: String = "de",
        existingPrompt: String? = nil
    ) {
        self.settings = settings
        self.customTerms = customTerms
        self.language = language
        self.existingPrompt = existingPrompt
    }

    // MARK: - Recording State

    var isRecording: Bool { recorder.isRecording }
    var audioLevel: Float { recorder.audioLevel }

    // MARK: - Workflow Protocol

    func start() {
        phase = .running("Aufnahme läuft ...")
        recorder.startRecording()

        if let error = recorder.errorMessage {
            phase = .error(error)
        }
    }

    func stop() {
        if recorder.isRecording {
            recorder.stopRecording()
            guard !TranscriptionQualityService.shouldRejectRecording(duration: recorder.lastRecordingDuration) else {
                recorder.discardRecording()
                phase = .error("Keine Aufnahme erkannt.")
                return
            }
            processRecording()
        } else {
            processingTask?.cancel()
            phase = .idle
        }
    }

    func reset() {
        processingTask?.cancel()
        if recorder.isRecording {
            recorder.stopRecording()
        }
        recorder.discardRecording()
        phase = .idle
    }

    // MARK: - Two-Phase Processing: Whisper -> GPT prompt engineering

    private func processRecording() {
        guard let url = recorder.recordingURL else {
            phase = .error("Keine Aufnahme vorhanden.")
            return
        }

        phase = .running("Wird transkribiert ...")
        let recordingDuration = recorder.lastRecordingDuration
        let vocabularyHints = recordingDuration >= 0.9 ? customTerms : []

        processingTask = Task {
            defer {
                try? FileManager.default.removeItem(at: url)
            }

            do {
                // Phase 1: Whisper transcription
                let rawText = try await TranscriptionService.transcribe(
                    audioURL: url,
                    customTerms: vocabularyHints,
                    language: language
                )
                let cleanedRawText = TranscriptionQualityService.cleanedTranscript(rawText)
                guard !TranscriptionQualityService.isLikelyArtifact(cleanedRawText, recordingDuration: recordingDuration) else {
                    phase = .error("Keine Aufnahme erkannt.")
                    return
                }

                if Task.isCancelled { return }

                // Phase 2: Turn the transcript into a structured agent prompt, or
                // merge it into an existing one for a follow-up dictation.
                let engineered: String
                if let existingPrompt,
                   !existingPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    phase = .running("Prompt wird aktualisiert ...")
                    engineered = try await LLMService.mergePrompt(
                        existingPrompt: existingPrompt,
                        newTranscript: cleanedRawText,
                        settings: settings
                    )
                } else {
                    phase = .running("Prompt wird erstellt ...")
                    engineered = try await LLMService.engineerPrompt(
                        transcript: cleanedRawText,
                        settings: settings
                    )
                }

                let cleanedEngineered = TranscriptionQualityService.cleanedTranscript(engineered)
                phase = .done(cleanedEngineered)
                onOutput?(cleanedEngineered)
            } catch {
                phase = .error(error.localizedDescription)
            }
        }
    }
}
