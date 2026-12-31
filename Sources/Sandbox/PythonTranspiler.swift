import Foundation

/// Лёгкий транслятор подмножества Python в JavaScript для выполнения в JavaScriptCore.
/// Поддерживает: переменные, арифметику, строки, списки, print, if/elif/else,
/// for (в т.ч. range), while, def/return, основные встроенные функции.
enum PythonTranspiler {
    struct Statement {
        let code: String
        let opensBlock: Bool
    }

    static func transpile(_ source: String) -> String {
        var out: [String] = [
            "function __len(x) { return (x && x.length !== undefined) ? x.length : Object.keys(x).length; }",
            "function __range(n) { var r = []; for (var i = 0; i < n; i++) r.push(i); return r; }"
        ]
        var blocks: [Int] = []
        for rawLine in source.components(separatedBy: .newlines) {
            let line = stripComment(rawLine)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let indent = indentation(of: line)
            while let top = blocks.last, indent <= top {
                out.append("}")
                blocks.removeLast()
            }
            guard let statement = convert(trimmed) else { continue }
            out.append(statement.code)
            if statement.opensBlock { blocks.append(indent) }
        }
        while !blocks.isEmpty {
            out.append("}")
            blocks.removeLast()
        }
        return out.joined(separator: "\n")
    }

    // MARK: - Строки и отступы

    private static func indentation(of line: String) -> Int {
        var count = 0
        for ch in line {
            if ch == " " { count += 1 }
            else if ch == "\t" { count += 4 }
            else { break }
        }
        return count
    }

    private static func stripComment(_ line: String) -> String {
        var inString: Character?
        var escaped = false
        var result = ""
        for ch in line {
            if let quote = inString {
                result.append(ch)
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == quote { inString = nil }
                continue
            }
            if ch == "'" || ch == "\"" {
                inString = ch
                result.append(ch)
                continue
            }
            if ch == "#" { break }
            result.append(ch)
        }
        return result
    }

    /// Ищет двоеточие верхнего уровня (вне строк и скобок).
    private static func topLevelColon(in text: String) -> String.Index? {
        var depth = 0
        var inString: Character?
        var escaped = false
        var index = text.startIndex
        while index < text.endIndex {
            let ch = text[index]
            if let quote = inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == quote { inString = nil }
            } else if ch == "'" || ch == "\"" {
                inString = ch
            } else if "([{".contains(ch) {
                depth += 1
            } else if ")]}".contains(ch) {
                depth = max(0, depth - 1)
            } else if ch == ":" && depth == 0 {
                return index
            }
            index = text.index(after: index)
        }
        return nil
    }

    // MARK: - Операторы

    private static func convert(_ line: String) -> Statement? {
        let inlineBlock = splitBlockHeader(line)
        if let block = inlineBlock {
            return block
        }
        if line.hasPrefix("elif ") {
            let condition = String(line.dropFirst(5))
            return Statement(code: "else if (\(expression(condition))) {", opensBlock: true)
        }
        if line == "else" || line == "else:" {
            return Statement(code: "else {", opensBlock: true)
        }
        if line == "pass" { return Statement(code: "", opensBlock: false) }
        if line.hasPrefix("import ") || line.hasPrefix("from ") {
            return Statement(code: "// \(line)", opensBlock: false)
        }
        if line == "break" || line == "continue" {
            return Statement(code: line + ";", opensBlock: false)
        }
        if line.hasPrefix("return") {
            let rest = String(line.dropFirst(6)).trimmingCharacters(in: .whitespaces)
            return Statement(code: rest.isEmpty ? "return;" : "return \(expression(rest));", opensBlock: false)
        }
        if let assignment = convertAssignment(line) {
            return Statement(code: assignment, opensBlock: false)
        }
        return Statement(code: expression(line) + ";", opensBlock: false)
    }

    /// Обрабатывает заголовки блоков: `if ...:`, `for ...:`, `def ...:` и однострочные `if x: y`.
    private static func splitBlockHeader(_ line: String) -> Statement? {
        let keywords = ["if ", "elif ", "else:", "else ", "for ", "while ", "def "]
        guard keywords.contains(where: { line == $0 || line.hasPrefix($0) }),
              let colon = topLevelColon(in: line) else { return nil }
        let header = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
        let tail = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)

        let jsHeader: String
        if header.hasPrefix("if ") {
            jsHeader = "if (\(expression(String(header.dropFirst(3)))))"
        } else if header.hasPrefix("elif ") {
            jsHeader = "else if (\(expression(String(header.dropFirst(5)))))"
        } else if header == "else" {
            jsHeader = "else"
        } else if header.hasPrefix("while ") {
            jsHeader = "while (\(expression(String(header.dropFirst(6)))))"
        } else if header.hasPrefix("for ") {
            jsHeader = convertFor(String(header.dropFirst(4)))
        } else if header.hasPrefix("def ") {
            jsHeader = convertDef(String(header.dropFirst(4)))
        } else {
            return nil
        }

        if tail.isEmpty {
            return Statement(code: jsHeader + " {", opensBlock: true)
        }
        let body = convert(tail)?.code ?? (expression(tail) + ";")
        return Statement(code: "\(jsHeader) { \(body) }", opensBlock: false)
    }

    private static func convertFor(_ spec: String) -> String {
        let trimmed = spec.trimmingCharacters(in: .whitespaces)
        guard let range = trimmed.range(of: " in ") else { return "for (var __x of [])" }
        let variable = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        let iterable = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespaces)

        if iterable.hasPrefix("range("), iterable.hasSuffix(")") {
            let inner = String(iterable.dropFirst(6).dropLast())
            let args = splitArguments(inner)
            if args.count == 1 {
                let end = expression(args[0])
                return "for (var \(variable) = 0; \(variable) < (\(end)); \(variable)++)"
            }
            if args.count >= 2 {
                let start = expression(args[0])
                let end = expression(args[1])
                let step = args.count >= 3 ? expression(args[2]) : "1"
                return "for (var \(variable) = (\(start)); (\(step)) > 0 ? \(variable) < (\(end)) : \(variable) > (\(end)); \(variable) += (\(step)))"
            }
        }
        return "for (var \(variable) of (\(expression(iterable))))"
    }

    private static func convertDef(_ spec: String) -> String {
        let trimmed = spec.trimmingCharacters(in: .whitespaces)
        guard let open = trimmed.firstIndex(of: "("), trimmed.hasSuffix(")") else {
            return "function \(trimmed)()"
        }
        let name = String(trimmed[..<open]).trimmingCharacters(in: .whitespaces)
        let params = String(trimmed[trimmed.index(after: open)..<trimmed.index(before: trimmed.endIndex)])
        return "function \(name)(\(params))"
    }

    private static func convertAssignment(_ line: String) -> String? {
        // Простое присваивание `x = ...` или `x += ...` (не ==, <=, >=, !=).
        let pattern = #"^([A-Za-z_][A-Za-z0-9_]*)\s*(=|\+=|-=|\*=|/=|//=|%=)\s*(.+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
              let nameRange = Range(match.range(at: 1), in: line),
              let opRange = Range(match.range(at: 2), in: line),
              let valueRange = Range(match.range(at: 3), in: line) else {
            return nil
        }
        let name = String(line[nameRange])
        let op = String(line[opRange])
        let value = expression(String(line[valueRange]))
        if op == "=" {
            return "var \(name) = \(value);"
        }
        return "\(name) \(op) \(value);"
    }

    private static func splitArguments(_ text: String) -> [String] {
        var result: [String] = []
        var current = ""
        var depth = 0
        var inString: Character?
        var escaped = false
        for ch in text {
            if let quote = inString {
                current.append(ch)
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == quote { inString = nil }
                continue
            }
            if ch == "'" || ch == "\"" {
                inString = ch
                current.append(ch)
            } else if "([{".contains(ch) {
                depth += 1
                current.append(ch)
            } else if ")]}".contains(ch) {
                depth = max(0, depth - 1)
                current.append(ch)
            } else if ch == "," && depth == 0 {
                result.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(ch)
            }
        }
        let last = current.trimmingCharacters(in: .whitespaces)
        if !last.isEmpty { result.append(last) }
        return result
    }

    // MARK: - Выражения

    static func expression(_ raw: String) -> String {
        let withFStrings = convertFStrings(raw)
        var result = ""
        var code = ""
        var index = withFStrings.startIndex
        while index < withFStrings.endIndex {
            let ch = withFStrings[index]
            if ch == "'" || ch == "\"" || ch == "`" {
                result += transformCode(code)
                code = ""
                let quote = ch
                var literal = String(ch)
                index = withFStrings.index(after: index)
                var escaped = false
                while index < withFStrings.endIndex {
                    let current = withFStrings[index]
                    literal.append(current)
                    index = withFStrings.index(after: index)
                    if escaped {
                        escaped = false
                    } else if current == "\\" {
                        escaped = true
                    } else if current == quote {
                        break
                    }
                }
                result += literal
            } else {
                code.append(ch)
                index = withFStrings.index(after: index)
            }
        }
        result += transformCode(code)
        return result
    }

    private static func convertFStrings(_ text: String) -> String {
        var result = text
        let patterns = ["f\"([^\"\\n]*)\"", "f'([^'\\n]*)'"]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let matches = regex.matches(in: result, range: NSRange(result.startIndex..., in: result))
            for match in matches.reversed() {
                guard let full = Range(match.range, in: result),
                      let innerRange = Range(match.range(at: 1), in: result) else { continue }
                var inner = String(result[innerRange])
                inner = inner.replacingOccurrences(of: "{{", with: "\u{1}")
                    .replacingOccurrences(of: "}}", with: "\u{2}")
                    .replacingOccurrences(of: "{", with: "${")
                    .replacingOccurrences(of: "\u{1}", with: "{")
                    .replacingOccurrences(of: "\u{2}", with: "}")
                result.replaceSubrange(full, with: "`\(inner)`")
            }
        }
        return result
    }

    private static func transformCode(_ code: String) -> String {
        var text = code
        let replacements: [(String, String)] = [
            ("\\bTrue\\b", "true"), ("\\bFalse\\b", "false"), ("\\bNone\\b", "null"),
            ("\\band\\b", "&&"), ("\\bor\\b", "||"), ("\\bnot\\b", "!"),
            ("\\bprint\\s*\\(", "console.log("),
            ("\\blen\\s*\\(", "__len("),
            ("\\bstr\\s*\\(", "String("),
            ("\\bint\\s*\\(", "parseInt("),
            ("\\bfloat\\s*\\(", "Number("),
            ("\\babs\\s*\\(", "Math.abs("),
            ("\\bmin\\s*\\(", "Math.min("),
            ("\\bmax\\s*\\(", "Math.max("),
            ("\\bround\\s*\\(", "Math.round("),
            ("\\.append\\s*\\(", ".push("),
            ("\\.upper\\s*\\(", ".toUpperCase("),
            ("\\.lower\\s*\\(", ".toLowerCase("),
            ("\\.strip\\s*\\(", ".trim("),
            ("\\.startswith\\s*\\(", ".startsWith("),
            ("\\.endswith\\s*\\(", ".endsWith(")
        ]
        for (pattern, replacement) in replacements {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            text = regex.stringByReplacingMatches(in: text, range: range, withTemplate: replacement)
        }
        return text
    }
}
