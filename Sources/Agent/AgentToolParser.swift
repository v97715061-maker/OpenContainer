import Foundation

/// Терпимый к ошибкам разбор JSON-вызовов инструментов из ответа LLM:
/// поддерживает markdown-обёртку, несколько вызовов в одном ответе,
/// «сырые» переводы строк внутри строк и обрезанный JSON.
enum AgentToolParser {
    static func parseToolCalls(_ text: String) -> [ToolCall] {
        let candidates = extractJSONObjects(from: text)
        var calls: [ToolCall] = []
        for raw in candidates {
            if let call = parseObject(raw) {
                calls.append(call)
            }
        }
        return calls
    }

    // MARK: - Извлечение объектов

    private static func extractJSONObjects(from text: String) -> [String] {
        let chars = Array(text)
        var results: [String] = []
        var index = 0
        while index < chars.count {
            guard chars[index] == "{" else {
                index += 1
                continue
            }
            var depth = 0
            var inString = false
            var escaped = false
            var end = index
            var closed = false
            var cursor = index
            while cursor < chars.count {
                let ch = chars[cursor]
                if inString {
                    if escaped {
                        escaped = false
                    } else if ch == "\\" {
                        escaped = true
                    } else if ch == "\"" {
                        inString = false
                    }
                } else if ch == "\"" {
                    inString = true
                } else if ch == "{" {
                    depth += 1
                } else if ch == "}" {
                    depth -= 1
                    if depth == 0 {
                        end = cursor
                        closed = true
                        break
                    }
                }
                cursor += 1
            }
            let sliceEnd = closed ? end + 1 : chars.count
            let candidate = String(chars[index..<sliceEnd])
            if candidate.contains("\"tool\"") || candidate.contains("\"name\"") {
                results.append(candidate)
            }
            index = closed ? end + 1 : chars.count
        }
        return results
    }

    // MARK: - Разбор одного объекта

    private static func parseObject(_ raw: String) -> ToolCall? {
        let prepared = sanitizeControlCharacters(in: raw)
        var dictionary = decodeDictionary(prepared)
        if dictionary == nil {
            dictionary = decodeDictionary(repairTruncatedJSON(prepared))
        }
        guard let object = dictionary else { return nil }

        let toolName = (object["tool"] as? String)
            ?? (object["name"] as? String)
            ?? ((object["function"] as? [String: Any])?["name"] as? String)
        guard let toolName, let tool = normalizeToolName(toolName) else { return nil }

        var rawArguments: [String: Any] = [:]
        if let args = object["arguments"] as? [String: Any] {
            rawArguments = args
        } else if let args = object["args"] as? [String: Any] {
            rawArguments = args
        } else if let args = object["parameters"] as? [String: Any] {
            rawArguments = args
        } else if let argsString = object["arguments"] as? String,
                  let data = argsString.data(using: .utf8),
                  let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            rawArguments = parsed
        } else {
            // Аргументы могут лежать на верхнем уровне рядом с "tool".
            for (key, value) in object where !["tool", "name", "function"].contains(key) {
                rawArguments[key] = value
            }
        }

        var arguments: [String: String] = [:]
        for (key, value) in rawArguments {
            let normalizedKey = normalizeArgumentKey(key)
            if let string = value as? String {
                arguments[normalizedKey] = string
            } else if let bool = value as? Bool {
                arguments[normalizedKey] = bool ? "true" : "false"
            } else if let number = value as? NSNumber {
                arguments[normalizedKey] = number.stringValue
            } else if let array = value as? [Any] {
                arguments[normalizedKey] = array.map { "\($0)" }.joined(separator: "\n")
            } else if let dict = value as? [String: Any],
                      let data = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys]),
                      let string = String(data: data, encoding: .utf8) {
                arguments[normalizedKey] = string
            }
        }
        return ToolCall(tool: tool, arguments: arguments)
    }

    private static func decodeDictionary(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func normalizeToolName(_ raw: String) -> AgentTool? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let direct = AgentTool(rawValue: name) { return direct }
        let aliases: [String: AgentTool] = [
            "write_file": .createFile, "writefile": .createFile, "createfile": .createFile,
            "replace_file": .editFile, "editfile": .editFile, "str_replace": .editFile,
            "read": .readFile, "readfile": .readFile, "view_file": .readFile,
            "delete": .deleteFile, "remove_file": .deleteFile, "deletefile": .deleteFile,
            "ls": .listFiles, "list_dir": .listFiles, "listfiles": .listFiles,
            "run_code": .runSandbox, "execute": .runSandbox, "run_javascript": .runSandbox,
            "analyze": .analyzeFile, "analyze_file_content": .analyzeFile,
            "compile": .compileCode, "run_terminal_command": .runTerminal,
            "terminal": .runTerminal, "shell": .runTerminal, "bash": .runTerminal,
            "run_shell": .runTerminal, "exec": .runTerminal
        ]
        return aliases[name]
    }

    private static func normalizeArgumentKey(_ raw: String) -> String {
        switch raw.lowercased() {
        case "path", "file", "file_path", "filepath", "name":
            return "filename"
        case "text", "body", "contents", "file_content", "code_content":
            return "content"
        case "cmd", "command_line":
            return "command"
        case "script", "source":
            return "code"
        default:
            return raw
        }
    }

    // MARK: - Починка JSON

    /// Экранирует невалидные управляющие символы (сырые переводы строк/табы) внутри строк.
    private static func sanitizeControlCharacters(in text: String) -> String {
        var result = ""
        var inString = false
        var escaped = false
        for ch in text {
            if inString {
                if escaped {
                    result.append(ch)
                    escaped = false
                } else if ch == "\\" {
                    result.append(ch)
                    escaped = true
                } else if ch == "\"" {
                    result.append(ch)
                    inString = false
                } else if ch == "\n" {
                    result.append("\\n")
                } else if ch == "\r" {
                    result.append("\\r")
                } else if ch == "\t" {
                    result.append("\\t")
                } else {
                    result.append(ch)
                }
            } else {
                if ch == "\"" {
                    inString = true
                }
                result.append(ch)
            }
        }
        return result
    }

    /// Закрывает незакрытую строку и скобки, убирает висячие запятые/ключи.
    private static func repairTruncatedJSON(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // Убираем обрамление ```json ... ```
        if result.hasPrefix("```") {
            let lines = result.components(separatedBy: .newlines)
            result = lines.dropFirst().joined(separator: "\n")
        }
        if result.hasSuffix("```") {
            result = String(result.dropLast(3))
        }
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)

        var state = analyze(result)
        if state.inString {
            if state.escaped { result.removeLast() }
            result.append("\"")
            state = analyze(result)
        }

        // Убираем висячие запятые и незавершённые пары "ключ":.
        var guardCounter = 0
        while guardCounter < 8, let last = result.last, last == "," || last == ":" || last.isWhitespace {
            guardCounter += 1
            if last.isWhitespace {
                result.removeLast()
            } else if last == "," {
                result.removeLast()
            } else if let separator = lastSeparatorIndex(in: result) {
                if result[separator] == "{" {
                    result = String(result[...separator])
                } else {
                    result = String(result[..<separator])
                }
            } else {
                result.removeLast()
            }
            result = result.trimmingCharacters(in: .whitespacesAndNewlines)
            state = analyze(result)
            if state.inString {
                if state.escaped { result.removeLast() }
                result.append("\"")
                state = analyze(result)
            }
        }

        for opener in state.stack.reversed() {
            result.append(opener == "{" ? "}" : "]")
        }
        return result
    }

    private static func analyze(_ text: String) -> (inString: Bool, escaped: Bool, stack: [Character]) {
        var inString = false
        var escaped = false
        var stack: [Character] = []
        for ch in text {
            if inString {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == "\"" {
                    inString = false
                }
            } else if ch == "\"" {
                inString = true
            } else if ch == "{" || ch == "[" {
                stack.append(ch)
            } else if ch == "}" || ch == "]" {
                if !stack.isEmpty { stack.removeLast() }
            }
        }
        return (inString, escaped, stack)
    }

    private static func lastSeparatorIndex(in text: String) -> String.Index? {
        var inString = false
        var escaped = false
        var last: String.Index?
        var index = text.startIndex
        while index < text.endIndex {
            let ch = text[index]
            if inString {
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == "\"" {
                    inString = false
                }
            } else if ch == "\"" {
                inString = true
            } else if ch == "," || ch == "{" {
                last = index
            }
            index = text.index(after: index)
        }
        return last
    }
}
