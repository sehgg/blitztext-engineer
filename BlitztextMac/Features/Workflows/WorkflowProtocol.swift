import Foundation

// MARK: - Workflow Types

enum WorkflowType: String, CaseIterable, Identifiable, Codable {
    case transcription
    case promptEngineer

    var id: String { rawValue }

    /// Modes shown in the main menu. Kept as a list so new modes can be added
    /// later without touching call sites.
    static var mainMenuCases: [WorkflowType] {
        allCases
    }

    var displayName: String {
        switch self {
        case .transcription: return "Blitztext"
        case .promptEngineer: return "Prompt-Engineer"
        }
    }

    var icon: String {
        switch self {
        case .transcription: return "mic.fill"
        case .promptEngineer: return "wand.and.stars"
        }
    }

    var subtitle: String {
        switch self {
        case .transcription: return "Sprache rein. Text raus."
        case .promptEngineer: return "Gedanken rein. Agent-Prompt raus."
        }
    }
}

// MARK: - Workflow State

enum WorkflowPhase: Equatable {
    case idle
    case running(String)
    case done(String)
    case error(String)

    var isActive: Bool {
        switch self {
        case .idle: return false
        default: return true
        }
    }
}

typealias WorkflowOutputHandler = @MainActor (String) -> Void
typealias WorkflowPhaseChangeHandler = @MainActor (WorkflowPhase) -> Void

// MARK: - Workflow Protocol

@MainActor
protocol Workflow: AnyObject, Observable {
    var type: WorkflowType { get }
    var phase: WorkflowPhase { get set }
    var isRecording: Bool { get }
    var onOutput: WorkflowOutputHandler? { get set }
    var onPhaseChange: WorkflowPhaseChangeHandler? { get set }

    func start()
    func stop()
    func reset()
}

// MARK: - App Settings

struct AppSettings: Codable {
    var hasSeenOnboarding: Bool = false
    var secureLocalModeEnabled: Bool = false
    var selectedLocalTranscriptionModelName: String = LocalTranscriptionService.recommendedFastModelName
    var hasAutoSelectedFastLocalModel: Bool = false

    init(
        hasSeenOnboarding: Bool = false,
        secureLocalModeEnabled: Bool = false,
        selectedLocalTranscriptionModelName: String = LocalTranscriptionService.recommendedFastModelName,
        hasAutoSelectedFastLocalModel: Bool = false
    ) {
        self.hasSeenOnboarding = hasSeenOnboarding
        self.secureLocalModeEnabled = secureLocalModeEnabled
        self.selectedLocalTranscriptionModelName = selectedLocalTranscriptionModelName
        self.hasAutoSelectedFastLocalModel = hasAutoSelectedFastLocalModel
    }

    enum CodingKeys: String, CodingKey {
        case hasSeenOnboarding
        case secureLocalModeEnabled
        case selectedLocalTranscriptionModelName
        case hasAutoSelectedFastLocalModel
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        hasSeenOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasSeenOnboarding) ?? false
        secureLocalModeEnabled = try container.decodeIfPresent(Bool.self, forKey: .secureLocalModeEnabled) ?? false
        selectedLocalTranscriptionModelName = try container.decodeIfPresent(
            String.self,
            forKey: .selectedLocalTranscriptionModelName
        ) ?? LocalTranscriptionService.recommendedFastModelName
        hasAutoSelectedFastLocalModel = try container.decodeIfPresent(
            Bool.self,
            forKey: .hasAutoSelectedFastLocalModel
        ) ?? false
    }
}

enum TranscriptionBackend: String, Codable {
    case remote
    case local
}

// MARK: - Workflow Settings

struct TranscriptionSettings: Codable {
    var language: String = "de"
    var customTerms: [String] = []

    init(language: String = "de", customTerms: [String] = []) {
        self.language = language
        self.customTerms = customTerms
    }

    enum CodingKeys: String, CodingKey {
        case language
        case customTerms
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        language = try container.decodeIfPresent(String.self, forKey: .language) ?? "de"
        customTerms = try container.decodeIfPresent([String].self, forKey: .customTerms) ?? []
    }
}

struct PromptEngineerSettings: Codable {
    static let defaultSystemPrompt = """
    Du bist ein Experte für Prompt-Engineering. Du erhältst ein gesprochenes, unstrukturiertes Transkript, in dem eine Person beschreibt, was ein KI-Agent tun soll. Formuliere daraus einen klaren, gut strukturierten Prompt für einen KI-Agenten.

    Enthalte, soweit aus dem Transkript ableitbar: das Ziel bzw. die Aufgabe, relevanten Kontext, konkrete Anforderungen und Einschränkungen sowie das gewünschte Ausgabeformat. Formuliere präzise und umsetzbar.

    Erfinde keine Fakten dazu, die nicht im Transkript stehen. Wenn etwas unklar bleibt, halte es allgemein statt zu spekulieren. Gib NUR den fertigen Prompt zurück, ohne Vorrede oder Erklärung.
    """

    var systemPrompt: String = PromptEngineerSettings.defaultSystemPrompt

    init(systemPrompt: String = PromptEngineerSettings.defaultSystemPrompt) {
        self.systemPrompt = systemPrompt
    }

    enum CodingKeys: String, CodingKey {
        case systemPrompt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let stored = try container.decodeIfPresent(String.self, forKey: .systemPrompt)
        systemPrompt = (stored?.isEmpty == false) ? stored! : PromptEngineerSettings.defaultSystemPrompt
    }
}
