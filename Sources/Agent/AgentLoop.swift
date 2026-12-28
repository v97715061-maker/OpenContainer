import Foundation

/// Цикл агента: принимает запрос, вызывает LLM, парсит JSON с инструментами и выполняет их.
final class AgentLoop {
    private let llmProvider: LLMProvider
    private let workspace: WorkspaceManager.Type
    private let sandbox: SandboxEngine

    /// Таймаут на один шаг агента (защита от зацикливания).
    private let stepTimeout: TimeInterval = 5.0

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
        // Шаг 1: просим LLM сгенерировать ответ с вызовом инструментов (JSON).
        let systemPrompt = """
        Ты — агент с доступом к следующим инструментам (вызывай их через JSON):
        - create_file: {"tool":"create_file","arguments":{"filename":"...","content":"..."}}
        - edit_file: {"tool":"edit_file","arguments":{"filename":"...","content":"..."}}
        - read_file: {"tool":"read_file","arguments":{"filename":"..."}}
        - delete_file: {"tool":"delete_file","arguments":{"filename":"..."}}
        - list_files: {"tool":"list_files","arguments":{}}
        - run_sandbox: {"tool":"run_sandbox","arguments":{"code":"..."}}

        Если инструмент не нужен, просто ответь текстом.
        Отвечай строго в формате JSON илиplain text.
        """

        let llmResponse = try await llmProvider.generate(prompt: systemPrompt + "\n\nПользователь: \(request)")

        // Попытка распарсить как вызов инструмента.
        if let toolCall = try? JSONDecoder().decode(ToolCall.self, from: Data(llmResponse.utf8)) {
            return try await executeToolCall(toolCall)
        }

        // Иначе возвращаем текст LLM как есть.
        return llmResponse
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
        }
    }
}
