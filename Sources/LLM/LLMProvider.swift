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
        // Заглушка: интеграция с llama.cpp добавляется на этапе 3.
        return "Локальная модель \(name) обработала: \(prompt)"
    }
}

/// Провайдер для OpenAI-совместимого API (OpenAI, DeepSeek, OpenRouter).
struct OpenAICompatibleProvider: LLMProvider {
    let name: String
    let apiEndpoint: URL
    let apiKey: String?
    var isLocal: Bool { false }

    func generate(prompt: String) async throws -> String {
        // Заглушка: сетевой слой добавляется на этапе 3.
        return "Удалённая модель \(name) ответила на: \(prompt)"
    }
}
