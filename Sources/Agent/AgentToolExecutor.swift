import Foundation

/// Результат выполнения одного инструмента агентом.
struct ToolExecution {
    let result: String
    let event: AgentEvent
    let change: FileChange?
}

/// Исполнение инструментов агента: файлы рабочей области, JavaScript-песочница
/// и встроенный Linux-терминал (`ocsh`). Не использует `Process`/`system`/`popen`.
final class AgentToolExecutor {
    private let sandbox: SandboxEngine
    private let shell: LinuxShell
    private let workspace: WorkspaceManager.Type

    init(
        sandbox: SandboxEngine = SandboxEngine(),
        shell: LinuxShell = LinuxShell(),
        workspace: WorkspaceManager.Type = WorkspaceManager.self
    ) {
        self.sandbox = sandbox
        self.shell = shell
        self.workspace = workspace
    }

    func execute(_ call: ToolCall) -> ToolExecution {
        switch call.tool {
        case .createFile: return createFile(call)
        case .editFile: return editFile(call)
        case .readFile: return readFile(call)
        case .analyzeFile: return analyzeFile(call)
        case .listFiles: return listFiles(call)
        case .deleteFile: return deleteFile(call)
        case .runSandbox: return runSandbox(call)
        case .compileCode: return compileCode(call)
        case .runTerminal: return runTerminal(call)
        case .runCode: return runCode(call)
        case .mcpCall: return fail(call, title: "MCP-инструмент", detail: "", result: "Ошибка: MCP-клиент недоступен")
        }
    }

    // MARK: - Файлы

    private func createFile(_ call: ToolCall) -> ToolExecution {
        guard let filename = call.arguments["filename"] else {
            return fail(call, title: "Создать файл", detail: "", result: "Ошибка: не указан filename")
        }
        guard let content = call.arguments["content"] else {
            return fail(call, title: "Создать \(displayPath(filename))", detail: "", result: "Ошибка: не указан content")
        }
        let url = workspace.resolve(relativePath: filename)
        let existed = FileManager.default.fileExists(atPath: url.path)
        do {
            try workspace.writeFile(at: url, content: content)
            let path = displayPath(filename)
            let kind: FileChangeKind = existed ? .modified : .created
            let message = existed ? "Файл \(filename) обновлён." : "Файл \(filename) создан."
            return ToolExecution(
                result: message,
                event: AgentEvent(
                    tool: call.tool,
                    title: existed ? "Изменить \(path)" : "Создать \(path)",
                    detail: path,
                    output: message,
                    status: .success,
                    isTerminal: false
                ),
                change: FileChange(path: path, kind: kind)
            )
        } catch {
            return fail(call, title: "Создать \(displayPath(filename))", detail: "", result: "Ошибка создания файла: \(error.localizedDescription)")
        }
    }

    private func editFile(_ call: ToolCall) -> ToolExecution {
        guard let filename = call.arguments["filename"], let content = call.arguments["content"] else {
            return fail(call, title: "Изменить файл", detail: "", result: "Ошибка: не указан filename или content")
        }
        let url = workspace.resolve(relativePath: filename)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return fail(call, title: "Изменить \(displayPath(filename))", detail: "", result: "Ошибка: файл \(filename) не существует (используйте create_file)")
        }
        do {
            try workspace.writeFile(at: url, content: content)
            let path = displayPath(filename)
            let message = "Файл \(filename) обновлён."
            return ToolExecution(
                result: message,
                event: AgentEvent(
                    tool: call.tool,
                    title: "Изменить \(path)",
                    detail: path,
                    output: message,
                    status: .success,
                    isTerminal: false
                ),
                change: FileChange(path: path, kind: .modified)
            )
        } catch {
            return fail(call, title: "Изменить \(displayPath(filename))", detail: "", result: "Ошибка изменения файла: \(error.localizedDescription)")
        }
    }

    private func readFile(_ call: ToolCall) -> ToolExecution {
        guard let filename = call.arguments["filename"] else {
            return fail(call, title: "Прочитать файл", detail: "", result: "Ошибка: не указан filename")
        }
        let url = workspace.resolve(relativePath: filename)
        do {
            let content = try workspace.readFile(at: url)
            return ok(call, title: "Прочитать \(displayPath(filename))", detail: displayPath(filename), output: content, result: "Содержимое \(filename):\n\(content)")
        } catch {
            return fail(call, title: "Прочитать \(displayPath(filename))", detail: "", result: "Ошибка чтения файла: \(error.localizedDescription)")
        }
    }

    private func analyzeFile(_ call: ToolCall) -> ToolExecution {
        guard let filename = call.arguments["filename"] else {
            return fail(call, title: "Анализ файла", detail: "", result: "Ошибка: не указан filename")
        }
        let url = workspace.resolve(relativePath: filename)
        do {
            let content = try workspace.readFile(at: url)
            let report = FileAnalyzer.analyze(filename: filename, content: content)
            return ok(call, title: "Проанализировать \(displayPath(filename))", detail: displayPath(filename), output: report, result: report)
        } catch {
            return fail(call, title: "Проанализировать \(displayPath(filename))", detail: "", result: "Ошибка анализа файла: \(error.localizedDescription)")
        }
    }

    private func listFiles(_ call: ToolCall) -> ToolExecution {
        do {
            let files = try workspace.listFilesRecursive()
            let output = files.isEmpty ? "Рабочая область пуста." : files.joined(separator: "\n")
            return ok(call, title: "Показать файлы", detail: "ls", output: output, result: output)
        } catch {
            return fail(call, title: "Показать файлы", detail: "", result: "Ошибка списка файлов: \(error.localizedDescription)")
        }
    }

    private func deleteFile(_ call: ToolCall) -> ToolExecution {
        guard let filename = call.arguments["filename"] else {
            return fail(call, title: "Удалить файл", detail: "", result: "Ошибка: не указан filename")
        }
        let url = workspace.resolve(relativePath: filename)
        do {
            try workspace.deleteFile(at: url)
            let path = displayPath(filename)
            let message = "Файл \(filename) удалён."
            return ToolExecution(
                result: message,
                event: AgentEvent(
                    tool: call.tool,
                    title: "Удалить \(path)",
                    detail: path,
                    output: message,
                    status: .success,
                    isTerminal: false
                ),
                change: FileChange(path: path, kind: .deleted)
            )
        } catch {
            return fail(call, title: "Удалить \(displayPath(filename))", detail: "", result: "Ошибка удаления файла: \(error.localizedDescription)")
        }
    }

    // MARK: - Среда выполнения

    private func runSandbox(_ call: ToolCall) -> ToolExecution {
        guard let code = call.arguments["code"] else {
            return fail(call, title: "Запустить код", detail: "", result: "Ошибка: не указан код", terminal: true)
        }
        let language = CodeLanguage.detect(
            explicit: call.arguments["language"],
            filename: call.arguments["filename"],
            code: code
        )
        if language == .javascript, let command = shellCommandIfApplicable(in: code) {
            return executeShellCommand(command, call: call, automatic: true)
        }
        let result = sandbox.run(code: code, language: language)
        let output = combinedOutput(result)
        let title = "Запустить (\(language.displayName))"
        if result.isSuccess {
            return ok(call, title: title, detail: code, output: output, result: "Результат (\(language.displayName)): \(result.stdout)", terminal: true)
        }
        return fail(call, title: title, detail: code, result: "Ошибка выполнения (\(language.displayName)):\n\(result.stderr)", terminal: true, output: output)
    }

    private func compileCode(_ call: ToolCall) -> ToolExecution {
        guard let code = call.arguments["code"] else {
            return fail(call, title: "Проверить код", detail: "", result: "Ошибка: не указан код", terminal: true)
        }
        let language = CodeLanguage.detect(
            explicit: call.arguments["language"],
            filename: call.arguments["filename"],
            code: code
        )
        if language == .javascript, let command = shellCommandIfApplicable(in: code) {
            return executeShellCommand(command, call: call, automatic: true)
        }
        let result = sandbox.run(code: code, language: language)
        let output = combinedOutput(result)
        if result.isSuccess {
            let summary = language.isExecutable ? "Код проверен и выполнен." : "Проверка синтаксиса пройдена."
            return ok(call, title: "Проверить (\(language.displayName))", detail: code, output: output, result: "\(summary)\nРезультат (\(language.displayName)): \(result.stdout)", terminal: true)
        }
        return fail(call, title: "Проверить (\(language.displayName))", detail: code, result: "Ошибка (\(language.displayName)):\n\(result.stderr)", terminal: true, output: output)
    }

    private func runCode(_ call: ToolCall) -> ToolExecution {
        var code = call.arguments["code"]
        let filename = call.arguments["filename"]
        if code == nil, let filename, !filename.isEmpty {
            do {
                code = try workspace.readFile(at: workspace.resolve(relativePath: filename))
            } catch {
                return fail(call, title: "Запустить \(displayPath(filename))", detail: "", result: "Ошибка чтения файла: \(error.localizedDescription)", terminal: true)
            }
        }
        guard let code else {
            return fail(call, title: "Запустить код", detail: "", result: "Ошибка: укажите filename или code", terminal: true)
        }
        let language = CodeLanguage.detect(
            explicit: call.arguments["language"],
            filename: filename,
            code: code
        )
        let label = filename?.isEmpty == false ? displayPath(filename!) : language.displayName
        if language == .shell {
            let output = shell.run(code)
            let text = output.text.isEmpty ? "(нет вывода)" : output.text
            if output.exitCode == 0 {
                return ok(call, title: "Запустить \(label)", detail: "$ bash \(label)", output: text, result: "Результат (Shell): \(output.text)", terminal: true)
            }
            return fail(call, title: "Запустить \(label)", detail: "$ bash \(label)", result: "Ошибка выполнения (Shell): \(output.text)", terminal: true, output: text)
        }
        let result = sandbox.run(code: code, language: language)
        let output = combinedOutput(result)
        let detail = filename?.isEmpty == false ? "$ run \(label)" : code
        if result.isSuccess {
            return ok(call, title: "Запустить \(label)", detail: detail, output: output, result: "Результат (\(language.displayName)): \(result.stdout)", terminal: true)
        }
        return fail(call, title: "Запустить \(label)", detail: detail, result: "Ошибка выполнения (\(language.displayName)):\n\(result.stderr)", terminal: true, output: output)
    }

    private func combinedOutput(_ result: ExecutionResult) -> String {
        if !result.stdout.isEmpty && !result.stderr.isEmpty {
            return result.stdout + "\n" + result.stderr
        }
        if !result.stdout.isEmpty { return result.stdout }
        if !result.stderr.isEmpty { return result.stderr }
        return "(нет вывода)"
    }

    private func runTerminal(_ call: ToolCall) -> ToolExecution {
        guard let command = call.arguments["command"], !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return fail(call, title: "Терминал", detail: "", result: "Ошибка: не указана команда", terminal: true)
        }
        return executeShellCommand(command, call: call, automatic: false)
    }

    /// Маленькие модели иногда кладут shell-команду (`ls -la`) в `run_sandbox`.
    /// Если код начинается с известной команды ocsh — выполняем его в терминале.
    private func shellCommandIfApplicable(in code: String) -> String? {
        var trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("$ ") { trimmed.removeFirst(2) }
        guard !trimmed.isEmpty else { return nil }
        let firstLine = trimmed.components(separatedBy: .newlines).first ?? trimmed
        guard let first = LinuxShell.tokenize(firstLine).first else { return nil }
        let base = first.split(separator: "/").last.map(String.init)?.lowercased() ?? first.lowercased()
        let names: Set<String> = [
            "ls", "dir", "cat", "cd", "pwd", "echo", "mkdir", "touch", "rm", "cp", "mv",
            "head", "tail", "wc", "grep", "find", "tree", "js", "node", "uname", "whoami",
            "hostname", "date", "env", "printenv", "history", "free", "df", "models",
            "neofetch", "help", "man"
        ]
        return names.contains(base) ? trimmed : nil
    }

    private func executeShellCommand(_ rawCommand: String, call: ToolCall, automatic: Bool) -> ToolExecution {
        var command = rawCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        if command.hasPrefix("$ ") { command.removeFirst(2) }
        let output = shell.run(command)
        let text = output.text.isEmpty ? "(нет вывода)" : output.text
        let prefix = automatic ? "Команда выполнена во встроенном терминале (run_terminal).\n" : ""
        if output.exitCode == 0 {
            return ok(
                call,
                title: "Терминал: \(command)",
                detail: "$ \(command)",
                output: text,
                result: prefix + "Результат: \(output.text)",
                terminal: true,
                eventTool: .runTerminal
            )
        }
        return fail(
            call,
            title: "Терминал: \(command)",
            detail: "$ \(command)",
            result: prefix + "Ошибка выполнения: \(output.text)",
            terminal: true,
            output: text,
            eventTool: .runTerminal
        )
    }

    // MARK: - Помощники

    private func ok(
        _ call: ToolCall,
        title: String,
        detail: String,
        output: String,
        result: String,
        terminal: Bool = false,
        eventTool: AgentTool? = nil
    ) -> ToolExecution {
        let trimmedOutput = String(output.prefix(2000))
        return ToolExecution(
            result: result,
            event: AgentEvent(
                tool: eventTool ?? call.tool,
                title: title,
                detail: detail,
                output: trimmedOutput,
                status: .success,
                isTerminal: terminal
            ),
            change: nil
        )
    }

    private func fail(
        _ call: ToolCall,
        title: String,
        detail: String,
        result: String,
        terminal: Bool = false,
        output: String? = nil,
        eventTool: AgentTool? = nil
    ) -> ToolExecution {
        ToolExecution(
            result: result,
            event: AgentEvent(
                tool: eventTool ?? call.tool,
                title: title,
                detail: detail,
                output: String((output ?? result).prefix(2000)),
                status: .failure,
                isTerminal: terminal
            ),
            change: nil
        )
    }

    private func displayPath(_ filename: String) -> String {
        var path = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        while path.hasPrefix("/") { path.removeFirst() }
        return path.isEmpty ? filename : path
    }
}
