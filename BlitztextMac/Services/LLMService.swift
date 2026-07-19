import Foundation

enum LLMError: LocalizedError {
    case notConfigured
    case networkError(String)
    case apiError(String)
    case noContent

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "OpenAI API Key fehlt. Bitte in den Einstellungen hinterlegen."
        case .networkError(let msg):
            return "Verbindungsproblem: \(msg)"
        case .apiError(let msg):
            return "Fehler von OpenAI: \(msg)"
        case .noContent:
            return "Keine Antwort erhalten. Bitte nochmal versuchen."
        }
    }
}

private struct OpenAIChatRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    let model: String
    let messages: [Message]
    let temperature: Double
}

private struct OpenAIChatResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }

        let message: Message?
    }

    let choices: [Choice]?
}

private struct OpenAIErrorResponse: Decodable {
    struct APIError: Decodable {
        let message: String?
    }

    let error: APIError?
}

enum LLMService {
    /// Model used for prompt engineering. gpt-4o gives noticeably better structure
    /// than the mini variant for this rewrite; change here to trade cost for speed.
    private static let promptEngineerModel = "gpt-4o"

    private static let chatCompletionsURL = URL(string: "https://api.openai.com/v1/chat/completions")!

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 45
        configuration.timeoutIntervalForResource = 45
        return URLSession(configuration: configuration)
    }()

    private static let mergeDirective = """
    Du erhältst zusätzlich einen bereits erstellten Prompt und neue, gesprochene Ergänzungen. Arbeite die neuen Informationen in die bestehende Struktur des vorhandenen Prompts ein: behalte vorhandene Gliederung und Inhalte bei und ergänze oder passe sie nur dort an, wo die neuen Informationen es erfordern. Erfinde nichts hinzu, was weder im vorhandenen Prompt noch in den Ergänzungen steht. Gib NUR den vollständigen, aktualisierten Prompt zurück.
    """

    static func engineerPrompt(
        transcript: String,
        settings: PromptEngineerSettings
    ) async throws -> String {
        try await complete(
            text: transcript,
            systemPrompt: settings.systemPrompt,
            model: promptEngineerModel,
            temperature: 0.3
        )
    }

    static func mergePrompt(
        existingPrompt: String,
        newTranscript: String,
        settings: PromptEngineerSettings
    ) async throws -> String {
        let user = """
        BISHERIGER PROMPT:
        \(existingPrompt)

        NEUE ERGÄNZUNGEN (gesprochen):
        \(newTranscript)
        """
        return try await complete(
            text: user,
            systemPrompt: settings.systemPrompt + "\n\n" + mergeDirective,
            model: promptEngineerModel,
            temperature: 0.3
        )
    }

    private static func complete(
        text: String,
        systemPrompt: String,
        model: String,
        temperature: Double
    ) async throws -> String {
        guard let apiKey = KeychainService.load(key: .openAIAPIKey) else {
            throw LLMError.notConfigured
        }

        let payload = OpenAIChatRequest(
            model: model,
            messages: [
                .init(role: "system", content: systemPrompt),
                .init(role: "user", content: text),
            ],
            temperature: temperature
        )

        var request = URLRequest(url: chatCompletionsURL)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 45
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw LLMError.networkError("Keine gültige Antwort")
        }

        guard httpResponse.statusCode == 200 else {
            throw LLMError.apiError(openAIErrorMessage(from: data) ?? "Status \(httpResponse.statusCode)")
        }

        let result = try JSONDecoder().decode(OpenAIChatResponse.self, from: data)
        guard let content = result.choices?.first?.message?.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LLMError.noContent
        }

        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func openAIErrorMessage(from data: Data) -> String? {
        (try? JSONDecoder().decode(OpenAIErrorResponse.self, from: data))?.error?.message
    }
}
