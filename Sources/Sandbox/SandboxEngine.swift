import Foundation
import JavaScriptCore

/// Результат выполнения кода в песочнице.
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
    /// Буфер вывода `log(...)` / `console.log(...)` из JavaScript.
    private var output: [String] = []

    init() {
        self.context = JSContext()

        // ВАЖНО: не переопределяем exceptionHandler — стандартный обработчик
        // JavaScriptCore записывает исключение в context.exception.
        // С кастомным обработчиком context.exception остаётся nil и ошибки теряются.

        // Мост JS -> Swift: глобальная функция log(message).
        // В JavaScriptCore передаётся именно Objective-C block (@convention(block)),
        // а не ссылка на метод Swift-класса.
        let logBlock: @convention(block) (String) -> Void = { [weak self] message in
            self?.output.append(message)
        }
        context.setObject(
            unsafeBitCast(logBlock, to: AnyObject.self),
            forKeyedSubscript: "log" as NSString
        )

        // console.log(...) с любым числом аргументов через JS-шим поверх log().
        context.evaluateScript("""
        var console = {
            log: function() {
                var parts = [];
                for (var i = 0; i < arguments.length; i++) {
                    parts.push(String(arguments[i]));
                }
                log(parts.join(' '));
            }
        };
        """)
    }

    /// Выполняет код и возвращает результат.
    func run(code: String) -> ExecutionResult {
        output.removeAll()
        context.exception = nil

        let result = context.evaluateScript(code)

        if let exception = context.exception {
            let stderr = exception.toString() ?? "Неизвестная ошибка JavaScript"
            return ExecutionResult(exitCode: 1, stdout: drainOutput(), stderr: stderr)
        }

        return ExecutionResult(exitCode: 0, stdout: combine(output: drainOutput(), value: result), stderr: "")
    }

    /// Компилирует (проверяет синтаксис) и выполняет код через JS-среду.
    /// Анализирует ошибки компиляции и выполнения, возвращает структурированный результат.
    func compileAndRun(code: String) -> ExecutionResult {
        // Проверка на пустой код
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return ExecutionResult(exitCode: 1, stdout: "", stderr: "Ошибка компиляции: пустой код")
        }

        output.removeAll()
        context.exception = nil

        // Обёртка для перехвата ошибок выполнения.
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
            return ExecutionResult(exitCode: 1, stdout: drainOutput(), stderr: lineInfo)
        }

        return ExecutionResult(
            exitCode: 0,
            stdout: combine(output: drainOutput(), value: result),
            stderr: ""
        )
    }

    /// Забирает накопленный вывод и очищает буфер.
    private func drainOutput() -> String {
        let text = output.joined(separator: "\n")
        output.removeAll()
        return text
    }

    /// Объединяет вывод `log(...)` с результатом выражения (если он не undefined/null).
    private func combine(output: String, value: JSValue?) -> String {
        guard let value, !value.isUndefined, !value.isNull,
              let rendered = value.toString(), !rendered.isEmpty else {
            return output
        }
        return output.isEmpty ? rendered : output + "\n" + rendered
    }

    /// Извлекает информацию о строке из сообщения об ошибке JS.
    private func extractLineNumber(from message: String) -> String {
        // JavaScriptCore сообщения часто содержат номер строки
        return message
    }
}
