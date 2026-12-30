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

    static let systemPrompt = """
    Ты — ИИ-ассистент внутри приложения OpenContainer на iPhone. Отвечай по делу, на языке пользователя.
    У тебя есть инструменты для работы с файлами в рабочей области пользователя и встроенной средой.
    Если пользователь просит создать, изменить, прочитать, удалить файл, показать список файлов,
    проанализировать файл или выполнить/проверить код — верни ТОЛЬКО один JSON-объект без пояснений и без markdown:
    {"tool":"create_file","arguments":{"filename":"...","content":"..."}}
    {"tool":"edit_file","arguments":{"filename":"...","content":"..."}}
    {"tool":"read_file","arguments":{"filename":"..."}}
    {"tool":"delete_file","arguments":{"filename":"..."}}
    {"tool":"list_files","arguments":{}}
    {"tool":"run_sandbox","arguments":{"code":"..."}}
    {"tool":"analyze_file","arguments":{"filename":"..."}}
    {"tool":"compile_code","arguments":{"code":"..."}}
    {"tool":"run_terminal","arguments":{"command":"ls -la"}}
    Правила:
    - В JSON обязательно экранируй переводы строк как \\n и кавычки как \\". JSON должен быть завершён.
    - run_sandbox и compile_code выполняют ТОЛЬКО JavaScript (движок JavaScriptCore), не Python и не Swift.
    - run_terminal выполняет команды встроенного shell (ls, cat, mkdir, rm, cp, mv, echo, grep, js, node и т.п.); рабочая папка — корень рабочей области.
    - Создавай файлы через create_file (например, script.py можно создать как текст, но выполнить Python нельзя).
    - После результата инструмента: если нужно ещё действие — вызови следующий инструмент JSON-ом, иначе дай короткий итоговый ответ пользователю.
    - Не выдумывай содержимое файлов: сначала прочитай их через read_file или list_files.
    В остальных случаях отвечай обычным текстом (можно использовать markdown).
    """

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
        onEvent: ((AgentEvent) -> Void)?
    ) async throws -> AgentResult {
        var conversation: [LLMMessage] = [.system(Self.systemPrompt)]
        conversation.append(contentsOf: messages.suffix(16))

        var events: [AgentEvent] = []
        var changes: [FileChange] = []
        var stats = GenerationStats()
        var finalText = ""
        var lastError = ""

        for step in 1...maxSteps {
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
                finalText = Self.composeFinalText(trimmed, events: events, changes: changes)
                break
            }

            conversation.append(.assistant(response))
            var toolResults: [String] = []
            for call in calls {
                let execution = executor.execute(call)
                events.append(execution.event)
                if let change = execution.change { changes.append(change) }
                onEvent?(execution.event)
                toolResults.append("[\(call.tool.rawValue)] \(execution.result)")
                if execution.result.hasPrefix("Ошибка") {
                    lastError = execution.result
                }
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
        }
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

    /// Добавляет к ответу модели итоговый отчёт: что сделано и какие файлы изменились.
    static func composeFinalText(_ text: String, events: [AgentEvent], changes: [FileChange]) -> String {
        var parts: [String] = []
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.isEmpty { parts.append(cleaned) }

        var summaryLines: [String] = []
        if !changes.isEmpty {
            summaryLines.append("**Файлы:**")
            var order: [String] = []
            var kinds: [String: FileChangeKind] = [:]
            for change in changes {
                if kinds[change.path] == nil { order.append(change.path) }
                kinds[change.path] = change.kind
            }
            for path in order {
                guard let kind = kinds[path] else { continue }
                let icon: String
                switch kind {
                case .created: icon = "＋"
                case .modified: icon = "✎"
                case .deleted: icon = "✕"
                }
                summaryLines.append("- \(icon) `\(path)` — \(kind.title)")
            }
        }
        let envEvents = events.filter { $0.isTerminal }
        if !envEvents.isEmpty {
            let described = envEvents.map { event -> String in
                let status = event.status == .success ? "успешно" : "ошибка"
                return "\(event.tool.displayName) (\(status))"
            }
            summaryLines.append("**Проверено через среду:** " + described.joined(separator: ", "))
        }
        if !summaryLines.isEmpty {
            if !parts.isEmpty { parts.append("") }
            parts.append(summaryLines.joined(separator: "\n"))
        }
        return parts.joined(separator: "\n")
    }
}
