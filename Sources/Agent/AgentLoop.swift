import Foundation

/// Ошибки агента.
enum AgentError: Error, LocalizedError {
    case maxRetriesExceeded(String)
    case invalidToolCall(String)

    var errorDescription: String? {
        switch self {
        case .maxRetriesExceeded(let msg): return "Превышено число попыток: \(msg)"
        case .invalidToolCall(let msg): return "Неверный вызов инструмента: \(msg)"
        }
    }
}

/// Пропускает потоковый текст в чат, но скрывает JSON-вызовы инструментов,
/// чтобы пользователь не видел служебный `{"tool":...}` в пузыре сообщения.
final class AgentStreamGate {
    private var buffer = ""
    private var decided = false
    private var suppressed = false
    private let enabled: Bool

    init(enabled: Bool) {
        self.enabled = enabled
    }

    func feed(_ token: String) -> String? {
        guard enabled else { return nil }
        if !decided {
            buffer += token
            let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let first = trimmed.first else { return nil }
            decided = true
            if first == "{" || first == "[" || first == "`" {
                suppressed = true
                buffer = ""
                return nil
            }
            let output = buffer
            buffer = ""
            return output
        }
        return suppressed ? nil : token
    }

    func flush() -> String? {
        guard enabled else { return nil }
        if !decided, !buffer.isEmpty {
            decided = true
            let output = buffer
            buffer = ""
            return output
        }
        return nil
    }
}

/// Цикл агента: вызывает LLM, распознаёт JSON-вызовы инструментов, выполняет их,
/// возвращает результаты модели и собирает итоговый отчёт об изменениях.
final class AgentLoop {
    private let llmProvider: LLMProvider
    private let executor: AgentToolExecutor

    /// Максимальное число шагов (вызовов LLM) в одном запросе.
    private let maxSteps = 8

    init(
        llmProvider: LLMProvider,
        workspace: WorkspaceManager.Type = WorkspaceManager.self,
        sandbox: SandboxEngine = SandboxEngine()
    ) {
        self.llmProvider = llmProvider
        self.executor = AgentToolExecutor(sandbox: sandbox, workspace: workspace)
    }

    /// Упрощённая точка входа для одного запроса без истории.
    func handleRequest(_ request: String) async throws -> String {
        try await handleRequest(messages: [.user(request)], onToken: nil)
    }

    /// Основная точка входа: история диалога (без system) + потоковый callback токенов.
    func handleRequest(messages: [LLMMessage], onToken: ((String) -> Void)? = nil) async throws -> String {
        let result = try await handleRequest(messages: messages, onToken: onToken, onEvent: nil)
        return result.text
    }

    /// Полный цикл агента с событиями инструментов, изменениями файлов и статистикой.
    func handleRequest(
        messages: [LLMMessage],
        onToken: ((String) -> Void)?,
        onEvent: ((AgentEvent) -> Void)?,
        onStatus: ((String) -> Void)? = nil
    ) async throws -> AgentResult {
        if !MCPStore.load().isEmpty {
            onStatus?("Проверяю MCP-серверы…")
        }
        let mcpSummary = MCPStore.load().isEmpty ? "" : await MCPManager.summary()
        var conversation = Self.prepareConversation(
            from: messages,
            systemPrompt: AgentPrompt.build(mcpSummary: mcpSummary)
        )
        let lastUserRequest = messages.last(where: { $0.role == "user" })?.content ?? ""

        var events: [AgentEvent] = []
        var changes: [FileChange] = []
        var stats = GenerationStats()
        var finalText = ""
        var lastError = ""
        var failureCounts: [String: Int] = [:]

        onStatus?("Подготовка запроса…")
        for step in 1...maxSteps {
            onStatus?(step == 1 ? "Модель думает…" : "Модель анализирует результат…")
            let gate = AgentStreamGate(enabled: onToken != nil)
            let stepStream: ((String) -> Void)? = onToken == nil ? nil : { token in
                if let visible = gate.feed(token) { onToken?(visible) }
            }
            var stepStats = GenerationStats()

            let response: String
            do {
                response = try await llmProvider.generate(
                    messages: conversation,
                    onToken: stepStream,
                    onStats: { stepStats = $0 }
                )
            } catch {
                if events.isEmpty { throw error }
                // Модель упала после выполненных инструментов — отдаём то, что уже сделано.
                finalText = Self.composeFinalText("", events: events, changes: changes)
                lastError = error.localizedDescription
                break
            }
            if let tail = gate.flush() { onToken?(tail) }
            stats = stats + stepStats

            let trimmed = response.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                if events.isEmpty { throw LLMProviderError.emptyResponse }
                finalText = Self.composeFinalText("", events: events, changes: changes)
                break
            }

            let calls = Self.parseToolCalls(trimmed)
            if calls.isEmpty {
                if step < maxSteps, Self.looksLikeMalformedToolCall(trimmed) {
                    lastError = "Не удалось разобрать JSON инструмента"
                    onStatus?("Исправляю JSON-вызов…")
                    conversation.append(.assistant(response))
                    conversation.append(.user("""
                    Твой предыдущий ответ похож на вызов инструмента, но это невалидный JSON.
                    Верни ТОЛЬКО один корректный JSON-объект, например:
                    {"tool":"create_file","arguments":{"filename":"hello.txt","content":"Привет"}}
                    Переводы строк внутри строк экранируй как \\n, кавычки как \\". Без пояснений и markdown.
                    """))
                    continue
                }
                // Маленькая модель иногда отвечает кодом в markdown вместо JSON —
                // создаём файл сами, чтобы агент действительно выполнил просьбу.
                if step < maxSteps,
                   let fallback = AgentFallback.toolCall(
                       forUserRequest: lastUserRequest,
                       assistantResponse: trimmed,
                       alreadyActed: !events.isEmpty
                   ) {
                    onStatus?("Создаю файл автоматически…")
                    let execution = executor.execute(fallback)
                    events.append(execution.event)
                    if let change = execution.change { changes.append(change) }
                    onEvent?(execution.event)
                    conversation.append(.assistant(response))
                    conversation.append(.user("""
                    Инструмент выполнен автоматически: [\(fallback.tool.rawValue)] \(execution.result)
                    Дай краткий итоговый ответ пользователю, не повторяй код и JSON.
                    """))
                    continue
                }
                finalText = Self.composeFinalText(trimmed, events: events, changes: changes)
                break
            }

            conversation.append(.assistant(response))
            var toolResults: [String] = []
            var executedAny = false
            for call in calls {
                let signature = Self.failureSignature(for: call)
                if (failureCounts[signature] ?? 0) >= 1 {
                    // Маленькие модели любят повторять один и тот же сбойный вызов.
                    toolResults.append("[\(call.tool.rawValue)] Этот вызов уже завершился ошибкой — не повторяй его, выбери другой инструмент или дай итог.")
                    continue
                }
                let execution: ToolExecution
                if call.tool == .mcpCall {
                    onStatus?("MCP: \(call.arguments["server"] ?? "") / \(call.arguments["tool"] ?? "")")
                    execution = await MCPManager.execute(call)
                } else {
                    onStatus?("Выполняю: \(call.tool.displayName) \(Self.statusPreview(for: call))")
                    execution = executor.execute(call)
                }
                executedAny = true
                events.append(execution.event)
                if let change = execution.change { changes.append(change) }
                onEvent?(execution.event)
                let forModel = execution.result.count > 3500
                    ? String(execution.result.prefix(3500)) + "\n…(вывод обрезан)"
                    : execution.result
                toolResults.append("[\(call.tool.rawValue)] \(forModel)")
                if execution.event.status == .failure {
                    lastError = execution.result
                    failureCounts[signature, default: 0] += 1
                }
            }
            if !executedAny {
                let summary = Self.composeFinalText("", events: events, changes: changes)
                finalText = lastError.isEmpty ? summary : summary + "\n\nПоследняя ошибка: \(lastError)"
                break
            }
            let resultsText = toolResults.joined(separator: "\n")
            conversation.append(.user("""
            Результат выполнения инструментов:
            \(resultsText)
            Если требуется ещё действие — верни только JSON следующего инструмента. Иначе дай краткий итоговый ответ пользователю.
            """))

            if step == maxSteps {
                let summary = Self.composeFinalText("", events: events, changes: changes)
                finalText = lastError.isEmpty ? summary : summary + "\n\nПоследняя ошибка: \(lastError)"
            }
        }

        if finalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            finalText = Self.composeFinalText("", events: events, changes: changes)
            if !lastError.isEmpty { finalText += "\n\nПоследняя ошибка: \(lastError)" }
        }
        onStatus?("Готово")
        return AgentResult(text: finalText, events: events, changes: changes, stats: stats)
    }

    /// Разбор первого JSON-вызова инструмента (совместимость с тестами).
    static func parseToolCall(_ text: String) -> ToolCall? {
        AgentToolParser.parseToolCalls(text).first
    }

    /// Разбор всех вызовов инструментов в ответе.
    static func parseToolCalls(_ text: String) -> [ToolCall] {
        AgentToolParser.parseToolCalls(text)
    }

    /// Ответ похож на вызов инструмента, но JSON не разобрался — нужно попросить модель исправить.
    static func looksLikeMalformedToolCall(_ text: String) -> Bool {
        let lower = text.lowercased()
        let hasToolKey = lower.contains("\"tool\"") || lower.contains("\"name\"")
            || lower.contains("<tool_call>") || lower.contains("\"function\"")
        guard hasToolKey else { return false }
        let hasKnownTool = AgentTool.allCases.contains { lower.contains("\"\($0.rawValue)\"") }
            || lower.contains("write_file") || lower.contains("read_file") || lower.contains("run_shell")
        return hasKnownTool
    }

    /// Оставляет system-промпт и последние сообщения в разумном бюджете символов,
    /// чтобы модель не теряла инструкции из-за переполнения контекста.
    private static func prepareConversation(from messages: [LLMMessage], systemPrompt: String) -> [LLMMessage] {
        var result: [LLMMessage] = [.system(systemPrompt)]
        let recent = Array(messages.suffix(12))
        var budget = 5000
        var kept: [LLMMessage] = []
        for message in recent.reversed() {
            let limit = message.role == "assistant" ? 2500 : 5000
            let content = String(message.content.prefix(limit))
            if !kept.isEmpty && content.count > budget { break }
            kept.append(LLMMessage(role: message.role, content: content))
            budget -= content.count
        }
        result.append(contentsOf: kept.reversed())
        return result
    }

}
