import Foundation

extension SandboxEngine {
    /// Запускает или проверяет код на выбранном языке.
    func run(code: String, language: CodeLanguage) -> ExecutionResult {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return ExecutionResult(exitCode: 1, stdout: "", stderr: "Ошибка: пустой код")
        }
        switch language {
        case .javascript:
            return compileAndRun(code: code)
        case .python:
            let js = PythonTranspiler.transpile(code)
            let result = compileAndRun(code: js)
            if result.exitCode == 0 {
                return ExecutionResult(
                    exitCode: 0,
                    stdout: result.stdout,
                    stderr: ""
                )
            }
            return ExecutionResult(
                exitCode: 1,
                stdout: result.stdout,
                stderr: "Python: \(result.stderr)\n(поддерживается базовое подмножество Python: переменные, if/for/while, def, print, списки)"
            )
        case .json:
            do {
                _ = try JSONSerialization.jsonObject(with: Data(code.utf8))
                return ExecutionResult(exitCode: 0, stdout: "JSON корректен.", stderr: "")
            } catch {
                return ExecutionResult(exitCode: 1, stdout: "", stderr: "Ошибка JSON: \(error.localizedDescription)")
            }
        case .html:
            return validateMarkup(code: code, language: language, requiredTokens: ["<", ">"])
        case .css:
            return validateMarkup(code: code, language: language, requiredTokens: ["{", "}"])
        default:
            return validateMarkup(code: code, language: language, requiredTokens: [])
        }
    }

    /// Базовая проверка синтаксиса: сбалансированность скобок и кавычек.
    private func validateMarkup(
        code: String,
        language: CodeLanguage,
        requiredTokens: [String]
    ) -> ExecutionResult {
        for token in requiredTokens where !code.contains(token) {
            return ExecutionResult(
                exitCode: 1,
                stdout: "",
                stderr: "Ошибка \(language.displayName): отсутствует обязательный элемент «\(token)»"
            )
        }
        if let error = Self.balanceError(in: code) {
            return ExecutionResult(exitCode: 1, stdout: "", stderr: "Ошибка \(language.displayName): \(error)")
        }
        let lineCount = code.components(separatedBy: .newlines).count
        let note = language.isExecutable ? "" : "\n(Полноценный компилятор для \(language.displayName) недоступен на iPhone — выполнена базовая проверка синтаксиса.)"
        return ExecutionResult(
            exitCode: 0,
            stdout: "Проверка синтаксиса \(language.displayName) пройдена. Строк: \(lineCount)." + note,
            stderr: ""
        )
    }

    static func balanceError(in code: String) -> String? {
        var stack: [(Character, Int)] = []
        let pairs: [Character: Character] = [")": "(", "]": "[", "}": "{"]
        var inString: Character?
        var escaped = false
        var line = 1
        var inLineComment = false
        var inBlockComment = false
        var previous: Character = " "

        for ch in code {
            if ch == "\n" {
                line += 1
                inLineComment = false
                escaped = false
                previous = ch
                continue
            }
            if inLineComment { previous = ch; continue }
            if inBlockComment {
                if previous == "*" && ch == "/" { inBlockComment = false }
                previous = ch
                continue
            }
            if let quote = inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == quote { inString = nil }
                previous = ch
                continue
            }
            if ch == "/" && previous == "/" {
                inLineComment = true
                previous = ch
                continue
            }
            if ch == "*" && previous == "/" {
                inBlockComment = true
                previous = ch
                continue
            }
            if ch == "'" || ch == "\"" || ch == "`" {
                inString = ch
            } else if ch == "(" || ch == "[" || ch == "{" {
                stack.append((ch, line))
            } else if let opener = pairs[ch] {
                guard let last = stack.popLast() else {
                    return "лишняя закрывающая скобка «\(ch)» в строке \(line)"
                }
                if last.0 != opener {
                    return "несовпадающая скобка «\(ch)» в строке \(line)"
                }
            }
            previous = ch
        }
        if inString != nil { return "незакрытая строка или кавычка" }
        if let unclosed = stack.last {
            return "не закрыта скобка «\(unclosed.0)» со строки \(unclosed.1)"
        }
        return nil
    }
}
