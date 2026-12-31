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
        guard let object = AgentJSONRepair.decodeDictionary(raw) ?? AgentLooseJSON.object(from: raw) else {
            return nil
        }

        let functionObject = object["function"] as? [String: Any]
        let toolName = (object["tool"] as? String)
            ?? (object["name"] as? String)
            ?? (functionObject?["name"] as? String)
        guard let toolName, let tool = normalizeToolName(toolName) else { return nil }

        var rawArguments: [String: Any] = [:]
        if let args = object["arguments"] as? [String: Any] {
            rawArguments = args
        } else if let args = object["args"] as? [String: Any] {
            rawArguments = args
        } else if let args = object["parameters"] as? [String: Any] {
            rawArguments = args
        } else if let args = object["input"] as? [String: Any] {
            rawArguments = args
        } else if let argsString = object["arguments"] as? String,
                  let parsed = AgentJSONRepair.decodeDictionary(argsString) {
            rawArguments = parsed
        } else if let fnArgs = functionObject?["arguments"] as? [String: Any] {
            rawArguments = fnArgs
        } else if let fnArgs = functionObject?["parameters"] as? [String: Any] {
            rawArguments = fnArgs
        }
        if rawArguments.isEmpty {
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

    private static func normalizeToolName(_ raw: String) -> AgentTool? {
        let trimmed = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \t\r\n\"'`"))
        let name = trimmed.lowercased()
        if let direct = AgentTool(rawValue: name) { return direct }
        let aliases: [String: AgentTool] = [
            "write_file": .createFile, "writefile": .createFile, "createfile": .createFile,
            "write_to_file": .createFile, "save_file": .createFile, "create": .createFile,
            "make_file": .createFile, "generate_file": .createFile,
            "replace_file": .editFile, "editfile": .editFile, "str_replace": .editFile,
            "read": .readFile, "readfile": .readFile, "view_file": .readFile,
            "delete": .deleteFile, "remove_file": .deleteFile, "deletefile": .deleteFile,
            "ls": .listFiles, "list_dir": .listFiles, "listfiles": .listFiles,
            "execute": .runSandbox, "run_javascript": .runSandbox,
        "run_code": .runCode, "exec_file": .runCode, "run_file": .runCode,
        "mcp": .mcpCall, "call_mcp": .mcpCall, "mcp_tool": .mcpCall,
            "js": .runSandbox, "node": .runSandbox,
            "analyze": .analyzeFile, "analyze_file_content": .analyzeFile,
            "compile": .compileCode, "run_terminal_command": .runTerminal,
            "terminal": .runTerminal, "shell": .runTerminal, "bash": .runTerminal,
            "run_shell": .runTerminal, "exec": .runTerminal, "shell_command": .runTerminal
        ]
        return aliases[name]
    }

    private static func normalizeArgumentKey(_ raw: String) -> String {
        switch raw.lowercased() {
        case "path", "file", "file_path", "filepath", "file_name", "filename", "name":
            return "filename"
        case "text", "body", "contents", "file_content", "code_content", "data":
            return "content"
        case "cmd", "command_line":
            return "command"
        case "script", "source":
            return "code"
        default:
            return raw
        }
    }

}
