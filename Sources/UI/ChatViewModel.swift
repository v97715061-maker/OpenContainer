import Foundation
import SwiftUI

/// Сообщение в чате.
struct ChatMessage: Identifiable, Equatable {
    let id: UUID
    let role: Role
    var content: String
    let date: Date
    var isStreaming: Bool
    var events: [AgentEvent]
    var changes: [FileChange]
    var stats: GenerationStats?

    enum Role: String, CaseIterable {
        case user, assistant, system
    }

    init(
        id: UUID = UUID(),
        role: Role,
        content: String,
        date: Date = Date(),
        isStreaming: Bool = false,
        events: [AgentEvent] = [],
        changes: [FileChange] = [],
        stats: GenerationStats? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.date = date
        self.isStreaming = isStreaming
        self.events = events
        self.changes = changes
        self.stats = stats
    }

    static func user(_ content: String) -> ChatMessage {
        ChatMessage(role: .user, content: content)
    }

    static func assistant(
        _ content: String,
        streaming: Bool = false,
        events: [AgentEvent] = [],
        changes: [FileChange] = [],
        stats: GenerationStats? = nil
    ) -> ChatMessage {
        ChatMessage(
            role: .assistant,
            content: content,
            isStreaming: streaming,
            events: events,
            changes: changes,
            stats: stats
        )
    }
}

/// Логика чата: отправка запроса провайдеру, потоковый вывод токенов, отмена.
@MainActor
final class ChatViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var isGenerating = false
    @Published var error: String?

    private var generationTask: Task<Void, Never>?
    private var cancellation: CancellationFlag?

    static let greeting = "Привет! Я ассистент OpenContainer. Спросите что угодно — или попросите создать файл, выполнить код или разобрать проект. Я умею работать с рабочей областью и встроенным Linux-терминалом."

    init() {
        messages = [.assistant(Self.greeting)]
    }

    func send(_ rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isGenerating else { return }

        error = nil
        messages.append(.user(text))

        let assistantID = UUID()
        messages.append(ChatMessage(id: assistantID, role: .assistant, content: "", isStreaming: true))
        isGenerating = true

        let history = messages
            .filter { !($0.id == assistantID) && !$0.content.isEmpty }
            .map { LLMMessage(role: $0.role.rawValue, content: $0.content) }

        let flag = CancellationFlag()
        cancellation = flag
        let startedAt = Date()

        var streamContinuation: AsyncStream<String>.Continuation!
        let tokenStream = AsyncStream<String> { continuation in
            streamContinuation = continuation
        }

        generationTask = Task { [weak self] in
            guard let self else { return }
            let consumer = Task { @MainActor [weak self] in
                for await token in tokenStream {
                    self?.appendToken(token, to: assistantID)
                }
            }

            do {
                let provider = try ProviderFactory.makeProvider(cancellation: flag)
                let loop = AgentLoop(llmProvider: provider)
                let result = try await loop.handleRequest(
                    messages: history,
                    onToken: { token in
                        streamContinuation.yield(token)
                    },
                    onEvent: { event in
                        Task { @MainActor [weak self] in
                            self?.upsert(event: event, in: assistantID)
                        }
                    }
                )
                streamContinuation.finish()
                await consumer.value
                self.finish(id: assistantID, finalText: result.text, errorMessage: nil, result: result, startedAt: startedAt)
            } catch is CancellationError {
                streamContinuation.finish()
                await consumer.value
                self.finish(id: assistantID, finalText: nil, errorMessage: nil, startedAt: startedAt)
            } catch LlamaEngineError.cancelled {
                streamContinuation.finish()
                await consumer.value
                self.finish(id: assistantID, finalText: nil, errorMessage: nil, startedAt: startedAt)
            } catch {
                streamContinuation.finish()
                await consumer.value
                let message = flag.isCancelled ? nil : error.localizedDescription
                self.finish(id: assistantID, finalText: nil, errorMessage: message, startedAt: startedAt)
            }
        }
    }

    /// Останавливает генерацию, сохраняя уже полученный текст.
    func stop() {
        cancellation?.cancel()
        generationTask?.cancel()
    }

    /// Очищает историю чата.
    func clear() {
        stop()
        messages = [.assistant(Self.greeting)]
        error = nil
    }

    private func appendToken(_ token: String, to id: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].content += token
    }

    /// Живое добавление события инструмента (пока агент работает).
    private func upsert(event: AgentEvent, in id: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        if let eventIndex = messages[index].events.firstIndex(where: { $0.id == event.id }) {
            messages[index].events[eventIndex] = event
        } else {
            messages[index].events.append(event)
        }
    }

    private func finish(
        id: UUID,
        finalText: String?,
        errorMessage: String?,
        result: AgentResult? = nil,
        startedAt: Date? = nil
    ) {
        if let index = messages.firstIndex(where: { $0.id == id }) {
            if let finalText, !finalText.isEmpty {
                messages[index].content = finalText
            }
            if let result {
                messages[index].events = result.events
                messages[index].changes = result.changes
                messages[index].stats = Self.ensureStats(
                    result.stats,
                    text: messages[index].content,
                    startedAt: startedAt
                )
            } else if let startedAt {
                messages[index].stats = Self.ensureStats(
                    GenerationStats(),
                    text: messages[index].content,
                    startedAt: startedAt
                )
            }
            messages[index].isStreaming = false
            if messages[index].content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                messages[index].content = errorMessage.map { "⚠️ \($0)" } ?? "Генерация остановлена."
            }
        }
        if let errorMessage {
            error = errorMessage
        }
        isGenerating = false
        generationTask = nil
        cancellation = nil
    }

    /// Гарантирует, что бенчмарк будет показан даже если провайдер не прислал статистику.
    private static func ensureStats(
        _ stats: GenerationStats,
        text: String,
        startedAt: Date?
    ) -> GenerationStats {
        var result = stats
        if result.duration <= 0, let startedAt {
            result.duration = Date().timeIntervalSince(startedAt)
        }
        if result.generationDuration <= 0 {
            result.generationDuration = max(result.duration, 0.01)
        }
        if result.completionTokens <= 0 {
            result.completionTokens = max(1, text.count / 4)
        }
        if result.duration <= 0 {
            result.duration = result.generationDuration
        }
        return result
    }
}
