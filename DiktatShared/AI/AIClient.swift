import Foundation

enum AIClientError: LocalizedError {
    case notConfigured
    case missingKey(AIProvider)
    case invalidAddress
    case http(Int, String?)
    case refused
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return String(localized: "Kein Modell-Anbieter eingerichtet. Bitte in den Einstellungen einen API-Key hinterlegen.")
        case .missingKey(let provider):
            return String(localized: "Für \(provider.displayName) fehlt der API-Key.")
        case .invalidAddress:
            return String(localized: "Die Adresse des Modell-Anbieters ist ungültig.")
        case .http(401, _), .http(403, _):
            return String(localized: "Der API-Key wurde abgelehnt. Bitte in den Einstellungen prüfen.")
        case .http(429, _):
            return String(localized: "Zu viele Anfragen oder das Guthaben beim Anbieter ist aufgebraucht.")
        case .http(let status, let message):
            return String(localized: "Fehler vom Modell-Anbieter (\(status))") + (message.map { ": \($0)" } ?? ".")
        case .refused:
            return String(localized: "Der Modell-Anbieter hat die Anfrage abgelehnt.")
        case .emptyResponse:
            return String(localized: "Keine Antwort vom Modell-Anbieter erhalten. Bitte nochmal versuchen.")
        }
    }
}

/// One instruction plus one text in, one text out. Talks directly to the provider,
/// so the text never passes through a Diktat server.
enum AIClient {
    static func complete(instruction: String, text: String, config: AIProviderConfig) async throws -> String {
        let key = APIKeyStore.key(for: config.provider)
        if config.provider.requiresAPIKey, key == nil {
            throw AIClientError.missingKey(config.provider)
        }
        switch config.provider.apiStyle {
        case .openAICompatible:
            return try await openAICompatible(instruction: instruction, text: text, config: config, key: key)
        case .anthropic:
            return try await anthropic(instruction: instruction, text: text, config: config, key: key ?? "")
        }
    }

    /// Sends a tiny request to check address, key and model.
    static func testConnection(config: AIProviderConfig) async throws {
        _ = try await complete(instruction: "Antworte nur mit OK.", text: "Test", config: config)
    }

    // MARK: - OpenAI-compatible (OpenAI, Gemini, Mistral, OpenRouter, Ollama, ...)

    private static func openAICompatible(instruction: String, text: String, config: AIProviderConfig, key: String?) async throws -> String {
        guard let url = URL(string: trimmedBase(config.baseURL) + "/chat/completions") else {
            throw AIClientError.invalidAddress
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        // A local model may first have to be loaded into memory.
        request.timeoutInterval = config.isLocalServer ? 120 : 60
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let key {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        // No temperature: several current models only accept their default.
        var body: [String: Any] = [
            "model": config.model,
            "messages": [
                ["role": "system", "content": systemMessage(instruction, for: config)],
                ["role": "user", "content": text],
            ],
        ]
        if switchesOffThinking(config) {
            body["reasoning_effort"] = "none"
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        // Noted when the request leaves and when the answer is back: a server that is being
        // asked, or was just asked, is not woken as well.
        if config.isLocalServer {
            localContacts.note(config)
        }
        let json = try await send(request)
        if config.isLocalServer {
            localContacts.note(config)
        }
        guard
            let choices = json["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            let content = message["content"] as? String,
            !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            throw AIClientError.emptyResponse
        }
        let answer = strippingReasoning(content)
        guard !answer.isEmpty else { throw AIClientError.emptyResponse }
        return answer
    }

    /// Qwen3 thinks before it answers, which takes long and is not wanted for a rewrite. Local
    /// servers get `reasoning_effort: "none"` (Ollama: 0.3 s instead of 5 s and more with
    /// Qwen3.5); other models never see it.
    static func switchesOffThinking(_ config: AIProviderConfig) -> Bool {
        config.isLocalServer && config.model.lowercased().contains("qwen3")
    }

    /// Qwen3.0 and 3.8 also take "/no_think" in the instruction; Qwen3.5 ignores it, which is
    /// why `reasoning_effort` is sent as well.
    static func systemMessage(_ instruction: String, for config: AIProviderConfig) -> String {
        guard switchesOffThinking(config) else { return instruction }
        return instruction + "\n\n/no_think"
    }

    /// Reasoning models (Qwen3, DeepSeek-R1) put their thoughts in `<think>` tags in front of the
    /// answer. Only the answer is text for the user.
    ///
    /// With its thinking switched off, Qwen3.8 now and then still writes a closing tag without an
    /// opening one, with the answer before and again after it. What follows the last such tag is
    /// the answer; when nothing follows, it is what stands before.
    static func strippingReasoning(_ content: String) -> String {
        let answer = content
            .replacingOccurrences(of: "(?s)<think>.*?</think>", with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let stray = answer.range(of: "</think>", options: [.backwards, .caseInsensitive]) else { return answer }
        let after = answer[stray.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        if !after.isEmpty { return after }
        return answer[..<stray.lowerBound]
            .replacingOccurrences(of: "</think>", with: "", options: .caseInsensitive)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Waking a model server

    /// A server asked this recently still has its model in memory (Ollama keeps it for five
    /// minutes by default), so it is not woken again.
    static let warmUpPause: TimeInterval = 60

    /// Whether to ask the server for its model now, while the user still speaks. Only a model
    /// server on this Mac or in the local network: it loads the model on the first request and
    /// drops it after a pause, which made the user wait for seconds after speaking (18 GB of
    /// Qwen3.8: 2 to 7 s). A hosted provider has nothing to load and every request there costs.
    static func shouldWarmUp(_ config: AIProviderConfig?, lastContact: Date?, now: Date = Date()) -> Bool {
        guard let config, config.isLocalServer else { return false }
        guard let lastContact else { return true }
        return now.timeIntervalSince(lastContact) >= warmUpPause
    }

    /// The smallest request that makes the server load the model: one token for "OK". It carries
    /// nothing of the dictation, which is still being spoken.
    static func warmUpBody(for config: AIProviderConfig) -> [String: Any] {
        var body: [String: Any] = [
            "model": config.model,
            "max_tokens": 1,
            "messages": [["role": "user", "content": "OK"]],
        ]
        if switchesOffThinking(config) {
            body["reasoning_effort"] = "none"
        }
        return body
    }

    /// Asks a local model server for its model and waits for nothing: the answer and any error
    /// are dropped. The dictation's own request follows later and reports what goes wrong.
    static func warmUp(config: AIProviderConfig) async {
        // Claimed before the answer: a second dictation during a slow load does not ask again.
        guard let url = URL(string: trimmedBase(config.baseURL) + "/chat/completions"),
              localContacts.claimWarmUp(for: config) else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let key = APIKeyStore.key(for: config.provider) {
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try? JSONSerialization.data(withJSONObject: warmUpBody(for: config))
        _ = try? await URLSession.shared.data(for: request)
    }

    /// When each local server was last asked for each model. Read and written from any task.
    final class LocalContacts: @unchecked Sendable {
        private let lock = NSLock()
        private var dates: [String: Date] = [:]

        private func key(_ config: AIProviderConfig) -> String { config.baseURL + "|" + config.model }

        /// A request to the server leaves now.
        func note(_ config: AIProviderConfig, now: Date = Date()) {
            lock.lock()
            defer { lock.unlock() }
            dates[key(config)] = now
        }

        /// True for the one caller that may wake the server now; the contact is noted in the
        /// same step, so of several starts at once only one asks.
        func claimWarmUp(for config: AIProviderConfig, now: Date = Date()) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard AIClient.shouldWarmUp(config, lastContact: dates[key(config)], now: now) else { return false }
            dates[key(config)] = now
            return true
        }
    }

    private static let localContacts = LocalContacts()

    // MARK: - Anthropic Messages API

    private static func anthropic(instruction: String, text: String, config: AIProviderConfig, key: String) async throws -> String {
        guard let url = URL(string: trimmedBase(config.baseURL) + "/messages") else {
            throw AIClientError.invalidAddress
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        var body: [String: Any] = [
            "model": config.model,
            "max_tokens": 16_000,
            "system": instruction,
            "messages": [["role": "user", "content": text]],
        ]
        if supportsEffort(config.model) {
            // Short rewrites need little reasoning; keeps answers fast and cheap.
            body["output_config"] = ["effort": "low"]
        }
        if ["claude-opus-5", "claude-fable-5", "claude-fable-5-1"].contains(config.model) {
            // If a safety classifier declines, Anthropic retries on a suitable model server-side.
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            body["fallbacks"] = "default"
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let json = try await send(request)
        if (json["stop_reason"] as? String) == "refusal" {
            throw AIClientError.refused
        }
        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw AIClientError.emptyResponse }
        return text
    }

    // MARK: - Helpers

    /// `effort` exists on the current Opus, Sonnet and Fable models; Haiku 4.5 and
    /// older models reject it with a 400.
    private static func supportsEffort(_ model: String) -> Bool {
        ["claude-opus-5", "claude-fable", "claude-mythos", "claude-sonnet-5", "claude-opus-4-8",
         "claude-opus-4-7", "claude-opus-4-6", "claude-sonnet-4-6"].contains { model.hasPrefix($0) }
    }

    private static func send(_ request: URLRequest) async throws -> [String: Any] {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(status) else {
            throw AIClientError.http(status, errorMessage(in: json))
        }
        return json
    }

    /// Both API styles nest the message under "error".
    private static func errorMessage(in json: [String: Any]) -> String? {
        if let error = json["error"] as? [String: Any] {
            return error["message"] as? String
        }
        return json["error"] as? String
    }

    private static func trimmedBase(_ base: String) -> String {
        base.trimmingCharacters(in: CharacterSet(charactersIn: "/ ").union(.whitespacesAndNewlines))
    }
}
