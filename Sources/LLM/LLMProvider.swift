import Foundation

/// Протокол провайдера языка модели (локальная .gguf или удалённый API).
protocol LLMProvider {
    var name: String { get }
    var isLocal: Bool { get }
    func generate(prompt: String) async throws -> String
}

/// Локальный провайдер для .gguf моделей (llama.cpp / LLM.swift).
struct LocalLlamaProvider: LLMProvider {
    let name: String
    let modelURL: URL
    var isLocal: Bool { true }

    func generate(prompt: String) async throws -> String {
        // Заглушка: реальная интеграция с llama.cpp / LLM.swift добавляется отдельно.
        // modelURL указывает на .gguf-файл в Application Support/Models.
        return "[Локальная модель \(name)] Обработано: \(prompt)"
    }
}

/// Провайдер для OpenAI-совместимого API (OpenAI, DeepSeek, OpenRouter и др.).
struct OpenAICompatibleProvider: LLMProvider {
    let name: String
    let apiEndpoint: URL
    let apiKey: String?
    var isLocal: Bool { false }

    func generate(prompt: String) async throws -> String {
        var request = URLRequest(url: apiEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "model": name,
            "messages": [["role": "user", "content": prompt]],
            "temperature": 0.7
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw LLMProviderError.invalidResponse
        }

        struct Response: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String }
                let message: Message
            }
            let choices: [Choice]
        }

        let decoded = try JSONDecoder().decode(Response.self, from: data)
        guard let first = decoded.choices.first else {
            throw LLMProviderError.emptyResponse
        }
        return first.message.content
    }
}

enum LLMProviderError: Error, LocalizedError {
    case invalidResponse
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Неверный ответ от API"
        case .emptyResponse: return "Пустой ответ от API"
        }
    }
}
