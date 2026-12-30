import Foundation

/// Починка JSON-ответов маленьких моделей.
enum AgentJSONRepair {
    // MARK: - Починка JSON

    /// Терпимо декодирует JSON-объект: чинит escape-последовательности,
    /// управляющие символы, висячие запятые и обрезанный хвост.
    static func decodeDictionary(_ raw: String) -> [String: Any]? {
        let prepared = fixCommonJSONIssues(sanitizeControlCharacters(in: raw))
        if let exact = decodeExact(prepared) { return exact }
        return decodeExact(repairTruncatedJSON(prepared))
    }

    private static func decodeExact(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// Частые огрехи маленьких моделей: висячие запятые и невалидные
    /// escape-последовательности (`\d`, `\'` и т.п.) внутри строк.
    static func fixCommonJSONIssues(_ text: String) -> String {
        var unescaped = ""
        var inString = false
        var escaped = false
        let validEscapes: Set<Character> = ["\"", "\\", "/", "b", "f", "n", "r", "t", "u"]
        for ch in text {
            if inString {
                if escaped {
                    if validEscapes.contains(ch) {
                        unescaped.append(ch)
                    } else {
                        unescaped.append("\\")
                        unescaped.append(ch)
                    }
                    escaped = false
                } else if ch == "\\" {
                    unescaped.append(ch)
                    escaped = true
                } else if ch == "\"" {
                    unescaped.append(ch)
                    inString = false
                } else {
                    unescaped.append(ch)
                }
            } else {
                if ch == "\"" { inString = true }
                unescaped.append(ch)
            }
        }

        var result = ""
        inString = false
        escaped = false
        let chars = Array(unescaped)
        var index = 0
        while index < chars.count {
            let ch = chars[index]
            if inString {
                result.append(ch)
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == "\"" {
                    inString = false
                }
            } else if ch == "\"" {
                inString = true
                result.append(ch)
            } else if ch == "," {
                var lookahead = index + 1
                while lookahead < chars.count, chars[lookahead].isWhitespace { lookahead += 1 }
                if lookahead < chars.count, chars[lookahead] == "}" || chars[lookahead] == "]" {
                    // Пропускаем висячую запятую перед закрывающей скобкой.
                } else {
                    result.append(ch)
                }
            } else {
                result.append(ch)
            }
            index += 1
        }
        return result
    }

    /// Экранирует невалидные управляющие символы (сырые переводы строк/табы) внутри строк.
    static func sanitizeControlCharacters(in text: String) -> String {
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
    static func repairTruncatedJSON(_ text: String) -> String {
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
