import Foundation

/// Аварийный разбор плохого JSON от маленьких моделей: достаёт имя инструмента
/// и строковые аргументы даже при неэкранированных кавычках или обрезанном ответе.
enum AgentLooseJSON {
    static func object(from raw: String) -> [String: Any]? {
        let toolName = firstMatch(#""(?:tool|name)"\s*:\s*"([^"]+)""#, in: raw)
            ?? functionName(in: raw)
        guard let toolName, !toolName.isEmpty else { return nil }

        var arguments: [String: Any] = [:]
        if let filename = firstMatch(#""(?:filename|file_path|filepath|path|file)"\s*:\s*"([^"]+)""#, in: raw) {
            arguments["filename"] = filename
        }
        for key in ["content", "code", "command"] {
            if let value = longString(key: key, in: raw) {
                arguments[key] = value
            }
        }
        return ["tool": toolName, "arguments": arguments]
    }

    /// `{"function":{"name":"create_file","arguments":...}}`
    private static func functionName(in raw: String) -> String? {
        firstMatch(#""function"\s*:\s*\{[^{}]*"name"\s*:\s*"([^"]+)""#, in: raw)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    /// Берёт всё после `"key": "` до закрывающей кавычки JSON (перед `}`/`]`/` ``` `)
    /// либо до конца текста, если ответ обрезан.
    private static func longString(key: String, in raw: String) -> String? {
        guard let keyRange = raw.range(of: "\"\(key)\"") else { return nil }
        var index = keyRange.upperBound
        while index < raw.endIndex, raw[index].isWhitespace { index = raw.index(after: index) }
        guard index < raw.endIndex, raw[index] == ":" else { return nil }
        index = raw.index(after: index)
        while index < raw.endIndex, raw[index].isWhitespace { index = raw.index(after: index) }
        guard index < raw.endIndex, raw[index] == "\"" else { return nil }
        index = raw.index(after: index)

        var body = String(raw[index...])
        if let fence = body.range(of: "```", options: .backwards) {
            let tail = body[fence.upperBound...]
            if tail.trimmingCharacters(in: CharacterSet(charactersIn: " \t\r\n}]")).isEmpty {
                body = String(body[..<fence.lowerBound])
            }
        }
        body = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if let lastQuote = body.lastIndex(of: "\"") {
            let tail = body[body.index(after: lastQuote)...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let closesJSON = tail.allSatisfy { "}],".contains($0) }
            if closesJSON {
                body = String(body[..<lastQuote])
            }
        }
        return unescape(body)
    }

    private static func unescape(_ text: String) -> String {
        var result = ""
        var iterator = text.makeIterator()
        var pending: Character?
        while let ch = pending ?? iterator.next() {
            pending = nil
            guard ch == "\\" else {
                result.append(ch)
                continue
            }
            guard let next = iterator.next() else {
                result.append("\\")
                break
            }
            switch next {
            case "n": result.append("\n")
            case "r": result.append("\r")
            case "t": result.append("\t")
            case "\"": result.append("\"")
            case "\\": result.append("\\")
            case "/": result.append("/")
            default:
                result.append("\\")
                result.append(next)
            }
        }
        return result
    }
}
