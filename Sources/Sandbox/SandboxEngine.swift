import Foundation
import JavaScriptCore

/// Результат выполнения кода в沙блоке.
struct ExecutionResult {
    let exitCode: Int
    let stdout: String
    let stderr: String

    var isSuccess: Bool { exitCode == 0 }
}

/// Изолированный движок выполнения кода.
/// ⚠️ Критично: не использует macOS-only API (Foundation.Process, system, popen).
/// Используется JavaScriptCore для выполнения JS-кода в изолированном контексте.
final class SandboxEngine {
    private let context: JSContext

    init() {
        self.context = JSContext()
        context.exceptionHandler = { _, exception in
            print("JS Exception: \(exception?.toString() ?? "unknown")")
        }
        // Базовые безопасные привязки
        context.setObject(unsafeBitcast(consoleLog, to: AnyObject.self), forKeyedSubscript: "log" as NSCopying & NSObjectProtocol)
    }

    private func consoleLog(_ arguments: [Any]?) {
        guard let args = arguments else { return }
        print(args.map { String(describing: $0) }.joined(separator: " "))
    }

    /// Выполняет код и возвращает результат.
    func run(code: String) -> ExecutionResult {
        let result = context.evaluateScript(code)
        let stdout = result?.toString() ?? ""
        let exitCode = (context.exception != nil) ? 1 : 0
        let stderr = context.exception?.toString() ?? ""
        return ExecutionResult(exitCode: exitCode, stdout: stdout, stderr: stderr)
    }

    /// Компилирует (проверяет синтаксис) и выполняет код через JS-среду.
    /// Анализирует ошибки компиляции и выполнения, возвращает структурированный результат.
    func compileAndRun(code: String) -> ExecutionResult {
        // Проверка на пустой код
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return ExecutionResult(exitCode: 1, stdout: "", stderr: "Ошибка компиляции: пустой код")
        }

        // Обёртка для захвата console.log и ошибок
        let wrapped = """
        (function() {
            try {
                \(code)
            } catch (e) {
                throw new Error("Runtime error: " + e.message);
            }
        })()
        """

        let result = context.evaluateScript(wrapped)

        if let exception = context.exception {
            let stderr = exception.toString() ?? "Неизвестная ошибка"
            // Пытаемся извлечь номер строки из сообщения JS
            let lineInfo = extractLineNumber(from: stderr)
            return ExecutionResult(exitCode: 1, stdout: "", stderr: lineInfo)
        }

        let stdout = result?.toString() ?? ""
        return ExecutionResult(exitCode: 0, stdout: stdout, stderr: "")
    }

    /// Извлекает информацию о строке из сообщения об ошибке JS.
    private func extractLineNumber(from message: String) -> String {
        // JavaScriptCore сообщения часто содержат номер строки
        return message
    }
}
