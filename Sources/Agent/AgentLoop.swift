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

/// Цикл агента: принимает запрос, вызывает LLM, парсит JSON с инструментами и выполняет их.
/// При ошибке инструмента agente анализирует её и пытается исправить (самокоррекция).
final class AgentLoop {
    private let llmProvider: LLMProvider
    private let workspace: WorkspaceManager.Type
    private let sandbox: SandboxEngine

    /// Максимальное число попыток самокоррекции при ошибке.
    private let maxCorrectionAttempts = 5

    init(
        llmProvider: LLMProvider,
        workspace: WorkspaceManager.Type = WorkspaceManager.self,
        sandbox: SandboxEngine = SandboxEngine()
    ) {
        self.llmProvider = llmProvider
        self.workspace = workspace
        self.sandbox = sandbox
    }

    func handleRequest(_ request: String) async throws -> String {
        var currentRequest = request

        for attempt in 1...maxCorrectionAttempts {
            let systemPrompt = """
            Ты — агент с доступом к следующим инструментам (вызывай их через JSON):
            - create_file: {"tool":"create_file","arguments":{"filename":"...","content":"..."}}
            - edit_file: {"tool":"edit_file","arguments":{"filename":"...","content":"..."}}
            - read_file: {"tool":"read_file","arguments":{"filename":"..."}}
            - delete_file: {"tool":"delete_file","arguments":{"filename":"..."}}
            - list_files: {"tool":"list_files","arguments":{}}
            - run_sandbox: {"tool":"run_sandbox","arguments":{"code":"..."}}
            - analyze_file: {"tool":"analyze_file","arguments":{"filename":"..."}}
            - compile_code: {"tool":"compile_code","arguments":{"code":"..."}}

            Если инструмент не нужен, просто ответь текстом.
            Отвечай строго в формате JSON или plain text.
            """

            let llmResponse = try await llmProvider.generate(prompt: systemPrompt + "\n\nПользователь: \(currentRequest)")

            // Попытка распарсить как вызов инструмента.
            if let toolCall = try? JSONDecoder().decode(ToolCall.self, from: Data(llmResponse.utf8)) {
                let result = try await executeToolCall(toolCall)

                // Если результат содержит ошибку — анализируем её и пробуем исправить.
                // Все сообщения об ошибках инструментов начинаются с "Ошибка".
                if result.hasPrefix("Ошибка") {
                    if attempt < maxCorrectionAttempts {
                        currentRequest = """
                        Предыдущая попытка завершилась ошибкой (попытка \(attempt) из \(maxCorrectionAttempts)):
                        \(result)

                        Проанализируй ошибку, найди причину и исправь её. Вызови инструмент снова с исправленными параметрами.
                        Если инструмент не нужен, ответь текстом с объяснением.
                        """
                        continue
                    } else {
                        throw AgentError.maxRetriesExceeded(result)
                    }
                }

                return result
            }

            // Иначе возвращаем текст LLM как есть.
            return llmResponse
        }

        throw AgentError.maxRetriesExceeded("Не удалось получить корректный ответ после \(maxCorrectionAttempts) попыток")
    }

    private func executeToolCall(_ call: ToolCall) async throws -> String {
        switch call.tool {
        case .createFile:
            guard let filename = call.arguments["filename"],
                  let content = call.arguments["content"] else {
                return "Ошибка: не указан filename или content"
            }
            do {
                try workspace.writeFile(named: filename, content: content)
                return "Файл \(filename) создан."
            } catch {
                return "Ошибка создания файла: \(error.localizedDescription)"
            }

        case .editFile:
            guard let filename = call.arguments["filename"],
                  let content = call.arguments["content"] else {
                return "Ошибка: не указан filename или content"
            }
            let url = workspace.documentsDirectory.appendingPathComponent(filename)
            guard FileManager.default.fileExists(atPath: url.path) else {
                return "Ошибка: файл \(filename) не существует (используйте create_file)"
            }
            do {
                try workspace.writeFile(named: filename, content: content)
                return "Файл \(filename) обновлён."
            } catch {
                return "Ошибка изменения файла: \(error.localizedDescription)"
            }

        case .readFile:
            guard let filename = call.arguments["filename"] else {
                return "Ошибка: не указан filename"
            }
            let url = workspace.documentsDirectory.appendingPathComponent(filename)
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
            let url = workspace.documentsDirectory.appendingPathComponent(filename)
            do {
                let content = try workspace.readFile(at: url)
                let analysis = analyzeFileContent(filename: filename, content: content)
                return analysis
            } catch {
                return "Ошибка анализа файла: \(error.localizedDescription)"
            }

        case .listFiles:
            do {
                let urls = try workspace.listFiles()
                let names = urls.map { $0.lastPathComponent }
                return names.isEmpty ? "Папка пуста." : names.joined(separator: "\n")
            } catch {
                return "Ошибка списка файлов: \(error.localizedDescription)"
            }

        case .deleteFile:
            guard let filename = call.arguments["filename"] else {
                return "Ошибка: не указан filename"
            }
            let url = workspace.documentsDirectory.appendingPathComponent(filename)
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
            } else {
                return "Ошибка выполнения: \(result.stderr)"
            }

        case .compileCode:
            guard let code = call.arguments["code"] else {
                return "Ошибка: не указан код"
            }
            let result = sandbox.compileAndRun(code: code)
            if result.isSuccess {
                return "Компиляция и выполнение успешены.\nРезультат: \(result.stdout)"
            } else {
                return "Ошибка компиляции: \(result.stderr)"
            }
        }
    }

    /// Анализ содержимого файла: не просто чтение, а структурный разбор.
    private func analyzeFileContent(filename: String, content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        let nonEmptyLines = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let maxLineLength = lines.map { $0.count }.max() ?? 0
        let longestLine = lines.enumerated().max(by: { $0.element.count < $1.element.count })?.element ?? ""

        var issues: [String] = []

        if content.isEmpty {
            issues.append("Файл пустой.")
        }

        if nonEmptyLines.count > 500 {
            issues.append("Файл большой (\(nonEmptyLines.count) строк) — рекомендуется разбить на модули.")
        }

        if maxLineLength > 120 {
            issues.append("Слишком длинная строка (\(maxLineLength) символов): «\(longestLine.prefix(80))…»")
        }

        // Проверка на оставленные маркеры
        for (index, line) in lines.enumerated() where line.contains("TODO") || line.contains("FIXME") || line.contains("XXX") {
            issues.append("Строка \(index + 1): найден маркер \(line.contains("TODO") ? "TODO" : line.contains("FIXME") ? "FIXME" : "XXX")")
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
