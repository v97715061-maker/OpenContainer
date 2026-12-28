import Foundation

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

    func run(code: String) -> ExecutionResult {
        let result = context.evaluateScript(code)
        let stdout = result?.toString() ?? ""
        let exitCode = (context.exception != nil) ? 1 : 0
        let stderr = context.exception?.toString() ?? ""
        return ExecutionResult(exitCode: exitCode, stdout: stdout, stderr: stderr)
    }
}
