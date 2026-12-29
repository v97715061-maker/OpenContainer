import Foundation
import JavaScriptCore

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

/// Цикл агента: принимает сообщения диалога, вызывает LLM, распознаёт JSON-вызовы
/// инструментов и выполняет их. При ошибке инструмента агент анализирует её
/// и пытается исправить вызов (самокоррекция, до 5 попыток).
final class AgentLoop {
    private let llmProvider: LLMProvider
    private let workspace: WorkspaceManager.Type
    private let sandbox: SandboxEngine

    /// Максимальное число попыток самокоррекции при ошибке.
    private let maxCorrectionAttempts = 5

    static let systemPrompt = """
    Ты — ИИ-ассистент внутри приложения OpenContainer на iPhone. Отвечай по делу, на языке пользователя.
    У тебя есть инструменты для работы с файлами в рабочей области пользователя.
    Если пользователь просит создать, изменить, прочитать, удалить файл, показать список файлов,
    проанализировать файл или выполнить/проверить код — верни ТОЛЬКО JSON без пояснений и без markdown:
    {"tool":"create_file","arguments":{"filename":"...","content":"..."}}
    {"tool":"edit_file","arguments":{"filename":"...","content":"..."}}
    {"tool":"read_file","arguments":{"filename":"..."}}
    {"tool":"delete_file","arguments":{"filename":"..."}}
    {"tool":"list_files","arguments":{}}
    {"tool":"run_sandbox","arguments":{"code":"..."}}
    {"tool":"analyze_file","arguments":{"filename":"..."}}
    {"tool":"compile_code","arguments":{"code":"..."}}
    В остальных случаях отвечай обычным текстом (можно использовать markdown).
    """

    init(
        llmProvider: LLMProvider,
        workspace: WorkspaceManager.Type = WorkspaceManager.self,
        sandbox: SandboxEngine = SandboxEngine()
    ) {
        self.llmProvider = llmProvider
        self.workspace = workspace
        self.sandbox = sandbox
    }

    /// Упрощённая точка входа для одного запроса без истории.
    func handleRequest(_ request: String) async throws -> String {
        try await handleRequest(messages: [.user(request)], onToken: nil)
    }

    /// Основная точка входа: история диалога (без system) + потоковый callback токенов.
    func handleRequest(messages: [LLMMessage], onToken: ((String) -> Void)? = nil) async throws -> String {
        var conversation: [LLMMessage] = [.system(Self.systemPrompt)]
        conversation.append(contentsOf: messages.suffix(16))

        for attempt in 1...maxCorrectionAttempts {
            let attemptOnToken: ((String) -> Void)? = attempt == 1 ? onToken : nil
            let response = try await llmProvider.generate(messages: conversation, onToken: attemptOnToken)
            let trimmed = response.trimmingCharacters(in: .whitespacesAndNewlines)

            if trimmed.isEmpty {
                throw LLMProviderError.emptyResponse
            }

            guard let toolCall = Self.parseToolCall(trimmed) else {
                return trimmed
            }

            let result = try await executeToolCall(toolCall)

            if result.hasPrefix("Ошибка") {
                if attempt < maxCorrectionAttempts {
                    conversation.append(.assistant(response))
                    conversation.append(.user("""
                    Инструмент вернул ошибку (попытка \(attempt) из \(maxCorrectionAttempts)):
                    \(result)
                    Проанализируй причину, исправь параметры и вызови инструмент снова.
                    Верни только JSON-вызов инструмента либо текстовый ответ, если инструмент не нужен.
                    """))
                    continue
                }
                throw AgentError.maxRetriesExceeded(result)
            }
            return result
        }

        throw AgentError.maxRetriesExceeded("Не удалось получить корректный ответ после \(maxCorrectionAttempts) попыток")
    }

    /// Разбор JSON-вызова инструмента (терпим к markdown-обёртке и нестроковым аргументам).
    static func parseToolCall(_ text: String) -> ToolCall? {
        var body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.hasPrefix("```") {
            // Убираем обрамление ```json ... ```
            let lines = body.components(separatedBy: .newlines)
            body = lines.dropFirst().dropLast().joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = body.firstIndex(of: "{"), let end = body.lastIndex(of: "}"), start < end else {
            return nil
        }
        let jsonText = String(body[start...end])
        guard let data = jsonText.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let toolName = object["tool"] as? String,
              let tool = AgentTool(rawValue: toolName) else {
            return nil
        }
        var arguments: [String: String] = [:]
        if let rawArgs = object["arguments"] as? [String: Any] {
            for (key, value) in rawArgs {
                if let bool = value as? Bool {
                    arguments[key] = bool ? "true" : "false"
                } else if let string = value as? String {
                    arguments[key] = string
                } else if let number = value as? NSNumber {
                    arguments[key] = number.stringValue
                }
            }
        }
        return ToolCall(tool: tool, arguments: arguments)
    }

    private func executeToolCall(_ call: ToolCall) async throws -> String {
        switch call.tool {
        case .createFile:
            guard let filename = call.arguments["filename"], let content = call.arguments["content"] else {
                return "Ошибка: не указан filename или content"
            }
            do {
                try workspace.writeFile(named: filename, content: content)
                return "Файл \(filename) создан."
            } catch {
                return "Ошибка создания файла: \(error.localizedDescription)"
            }

        case .editFile:
            guard let filename = call.arguments["filename"], let content = call.arguments["content"] else {
                return "Ошибка: не указан filename или content"
            }
            let url = workspace.resolve(relativePath: filename)
            guard FileManager.default.fileExists(atPath: url.path) else {
                return "Ошибка: файл \(filename) не существует (используйте create_file)"
            }
            do {
                try workspace.writeFile(at: url, content: content)
                return "Файл \(filename) обновлён."
            } catch {
                return "Ошибка изменения файла: \(error.localizedDescription)"
            }

        case .readFile:
            guard let filename = call.arguments["filename"] else {
                return "Ошибка: не указан filename"
            }
            let url = workspace.resolve(relativePath: filename)
            do {
                let content = try workspace.readFile(at: url)
                return "Содержимое \(filename):\n\(content)"
            } catch {
                return "Ошибка чтения файла: \(error.localizedDescription)"
            }

        case .analyzeFile:
            guard let filename = call.arguments["filename"] else {
                return "Ошибка: не указан filename"
            }
            let url = workspace.resolve(relativePath: filename)
            do {
                let content = try workspace.readFile(at: url)
                return analyzeFileContent(filename: filename, content: content)
            } catch {
                return "Ошибка анализа файла: \(error.localizedDescription)"
            }

        case .listFiles:
            do {
                let files = try workspace.listFilesRecursive()
                return files.isEmpty ? "Рабочая область пуста." : files.joined(separator: "\n")
            } catch {
                return "Ошибка списка файлов: \(error.localizedDescription)"
            }

        case .deleteFile:
            guard let filename = call.arguments["filename"] else {
                return "Ошибка: не указан filename"
            }
            let url = workspace.resolve(relativePath: filename)
            do {
                try workspace.deleteFile(at: url)
                return "Файл \(filename) удалён."
            } catch {
                return "Ошибка удаления файла: \(error.localizedDescription)"
            }

        case .runSandbox:
            guard let code = call.arguments["code"] else {
                return "Ошибка: не указан код"
            }
            let result = sandbox.run(code: code)
            if result.isSuccess {
                return "Результат: \(result.stdout)"
            }
            return "Ошибка выполнения: \(result.stderr)"

        case .compileCode:
            guard let code = call.arguments["code"] else {
                return "Ошибка: не указан код"
            }
            let result = sandbox.compileAndRun(code: code)
            if result.isSuccess {
                return "Компиляция и выполнение успешны.\nРезультат: \(result.stdout)"
            }
            return "Ошибка компиляции: \(result.stderr)"
        }
    }

    /// Анализ содержимого файла: не просто чтение, а структурный разбор.
    private func analyzeFileContent(filename: String, content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        let nonEmptyLines = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let maxLineLength = lines.map { $0.count }.max() ?? 0
        let longestLine = lines.enumerated().max(by: { $0.element.count < $1.element.count })?.element ?? ""

        var issues: [String] = []
        if content.isEmpty { issues.append("Файл пустой.") }
        if nonEmptyLines.count > 500 {
            issues.append("Файл большой (\(nonEmptyLines.count) строк) — рекомендуется разбить на модули.")
        }
        if maxLineLength > 120 {
            issues.append("Слишком длинная строка (\(maxLineLength) символов): «\(longestLine.prefix(80))…»")
        }
        for (index, line) in lines.enumerated() where line.contains("TODO") || line.contains("FIXME") || line.contains("XXX") {
            let marker = line.contains("TODO") ? "TODO" : (line.contains("FIXME") ? "FIXME" : "XXX")
            issues.append("Строка \(index + 1): найден маркер \(marker)")
        }

        var report = "Анализ файла \(filename):\n"
        report += "- Строк всего: \(lines.count)\n"
        report += "- Непустых строк: \(nonEmptyLines.count)\n"
        report += "- Максимальная длина строки: \(maxLineLength)\n"
        if issues.isEmpty {
            report += "- Проблем не выявлено."
        } else {
            report += "- Выявленные проблемы:\n" + issues.map { "  • \($0)" }.joined(separator: "\n")
        }
        return report
    }
}
