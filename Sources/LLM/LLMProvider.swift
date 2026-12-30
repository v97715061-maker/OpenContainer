import Foundation

/// Сообщение диалога для LLM.
struct LLMMessage: Codable, Identifiable, Equatable {
    let id: UUID
    let role: String
    let content: String

    init(id: UUID = UUID(), role: String, content: String) {
        self.id = id
        self.role = role
        self.content = content
    }

    static func system(_ content: String) -> LLMMessage { LLMMessage(role: "system", content: content) }
    static func user(_ content: String) -> LLMMessage { LLMMessage(role: "user", content: content) }
    static func assistant(_ content: String) -> LLMMessage { LLMMessage(role: "assistant", content: content) }
}

/// Потокобезопасный флаг отмены генерации.
final class CancellationFlag {
    private let lock = NSLock()
    private var value = false

    func cancel() {
        lock.lock()
        value = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/// Статистика одного запроса к LLM для бенчмарка в чате.
struct GenerationStats: Equatable {
    var duration: TimeInterval = 0
    var generationDuration: TimeInterval = 0
    var promptTokens: Int = 0
    var completionTokens: Int = 0

    var tokensPerSecond: Double {
        guard generationDuration > 0.001 else { return 0 }
        return Double(completionTokens) / generationDuration
    }

    static func + (lhs: GenerationStats, rhs: GenerationStats) -> GenerationStats {
        GenerationStats(
            duration: lhs.duration + rhs.duration,
            generationDuration: lhs.generationDuration + rhs.generationDuration,
            promptTokens: lhs.promptTokens + rhs.promptTokens,
            completionTokens: lhs.completionTokens + rhs.completionTokens
        )
    }
}

/// Провайдер языковой модели: локальный `.gguf` (llama.cpp) или удалённый OpenAI-совместимый API.
protocol LLMProvider {
    var name: String { get }
    var isLocal: Bool { get }
    func generate(messages: [LLMMessage], onToken: ((String) -> Void)?) async throws -> String
    func generate(
        messages: [LLMMessage],
        onToken: ((String) -> Void)?,
        onStats: ((GenerationStats) -> Void)?
    ) async throws -> String
}

extension LLMProvider {
    /// Расширенный вызов со статистикой; по умолчанию замеряется только время.
    func generate(
        messages: [LLMMessage],
        onToken: ((String) -> Void)?,
        onStats: ((GenerationStats) -> Void)?
    ) async throws -> String {
        let started = Date()
        let result = try await generate(messages: messages, onToken: onToken)
        onStats?(GenerationStats(
            duration: Date().timeIntervalSince(started),
            generationDuration: Date().timeIntervalSince(started),
            promptTokens: 0,
            completionTokens: max(1, result.count / 4)
        ))
        return result
    }

    func generate(messages: [LLMMessage]) async throws -> String {
        try await generate(messages: messages, onToken: nil)
    }

    func generate(prompt: String) async throws -> String {
        try await generate(messages: [.user(prompt)], onToken: nil)
    }
}

/// Локальный провайдер `.gguf`-моделей через llama.cpp (пакет LlamaSwift).
struct LocalLlamaProvider: LLMProvider {
    let name: String
    let modelURL: URL
    let cancellation: CancellationFlag?
    let maxTokens: Int
    var isLocal: Bool { true }

    init(name: String, modelURL: URL, cancellation: CancellationFlag? = nil, maxTokens: Int = 1024) {
        self.name = name
        self.modelURL = modelURL
        self.cancellation = cancellation
        self.maxTokens = maxTokens
    }

    func generate(messages: [LLMMessage], onToken: ((String) -> Void)?) async throws -> String {
        try await generate(messages: messages, onToken: onToken, onStats: nil)
    }

    func generate(
        messages: [LLMMessage],
        onToken: ((String) -> Void)?,
        onStats: ((GenerationStats) -> Void)?
    ) async throws -> String {
        let path = modelURL.path
        guard FileManager.default.fileExists(atPath: path) else {
            throw LLMProviderError.modelNotAvailable(modelURL.lastPathComponent)
        }
        let engine = LocalLlamaEngine.shared
        let flag = cancellation
        let limit = maxTokens
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let result = try engine.generate(
                        modelPath: path,
                        messages: messages,
                        maxTokens: limit,
                        temperature: 0.7,
                        isCancelled: { flag?.isCancelled ?? false },
                        onToken: { piece in onToken?(piece) },
                        onStats: { stats in onStats?(stats) }
                    )
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

/// Провайдер для OpenAI-совместимого API (OpenAI, DeepSeek, OpenRouter и др.) с потоковым выводом.
struct OpenAICompatibleProvider: LLMProvider {
    let name: String
    let apiEndpoint: URL
    let apiKey: String?
    var isLocal: Bool { false }

    init(name: String, apiEndpoint: URL, apiKey: String?) {
        self.name = name
        self.apiEndpoint = apiEndpoint
        self.apiKey = apiKey
    }

    private struct StreamChunk: Decodable {
        struct Choice: Decodable {
            struct Delta: Decodable { let content: String? }
            let delta: Delta?
        }
        let choices: [Choice]
    }

    private struct FullResponse: Decodable {
        struct Choice: Decodable {
            struct Message: Decodable { let content: String? }
            let message: Message
        }
        let choices: [Choice]
    }

    func generate(messages: [LLMMessage], onToken: ((String) -> Void)?) async throws -> String {
        try await generate(messages: messages, onToken: onToken, onStats: nil)
    }

    func generate(
        messages: [LLMMessage],
        onToken: ((String) -> Void)?,
        onStats: ((GenerationStats) -> Void)?
    ) async throws -> String {
        let started = Date()
        var chunks = 0
        var request = URLRequest(url: apiEndpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "model": name,
            "messages": messages.map { ["role": $0.role, "content": $0.content] },
            "temperature": 0.7,
            "stream": true
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw LLMProviderError.invalidResponse
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            var data = Data()
            for try await byte in bytes { data.append(byte) }
            var detail: String?
            if let text = String(data: data, encoding: .utf8) {
                detail = String(text.prefix(300))
            }
            throw LLMProviderError.httpError(httpResponse.statusCode, detail)
        }

        let contentType = httpResponse.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        if contentType.contains("text/event-stream") {
            let result = try await consumeStream(bytes: bytes, onToken: { delta in
                chunks += 1
                onToken?(delta)
            })
            let elapsed = Date().timeIntervalSince(started)
            onStats?(GenerationStats(
                duration: elapsed,
                generationDuration: elapsed,
                promptTokens: 0,
                completionTokens: chunks
            ))
            return result
        }

        // Сервер проигнорировал stream=true и вернул обычный JSON.
        var data = Data()
        for try await byte in bytes { data.append(byte) }
        let decoded = try JSONDecoder().decode(FullResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content, !content.isEmpty else {
            throw LLMProviderError.emptyResponse
        }
        onToken?(content)
        let elapsed = Date().timeIntervalSince(started)
        onStats?(GenerationStats(
            duration: elapsed,
            generationDuration: elapsed,
            promptTokens: 0,
            completionTokens: max(1, content.count / 4)
        ))
        return content
    }

    private func consumeStream(bytes: URLSession.AsyncBytes, onToken: ((String) -> Void)?) async throws -> String {
        var full = ""
        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let data = payload.data(using: .utf8),
                  let chunk = try? JSONDecoder().decode(StreamChunk.self, from: data),
                  let delta = chunk.choices.first?.delta?.content,
                  !delta.isEmpty else { continue }
            full += delta
            onToken?(delta)
        }
        guard !full.isEmpty else { throw LLMProviderError.emptyResponse }
        return full
    }
}

enum LLMProviderError: Error, LocalizedError {
    case invalidResponse
    case emptyResponse
    case modelNotAvailable(String)
    case noLocalModel
    case httpError(Int, String?)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Неверный ответ от API"
        case .emptyResponse:
            return "Пустой ответ от API"
        case .modelNotAvailable(let name):
            return "Файл модели \(name) не найден. Скачайте модель во вкладке «Модели»."
        case .noLocalModel:
            return "Локальная модель не установлена. Откройте вкладку «Модели» и скачайте рекомендованную модель для вашего устройства."
        case .httpError(let code, let detail):
            if let detail, !detail.isEmpty {
                return "Ошибка API (HTTP \(code)): \(detail)"
            }
            return "Ошибка API (HTTP \(code))"
        }
    }
}
