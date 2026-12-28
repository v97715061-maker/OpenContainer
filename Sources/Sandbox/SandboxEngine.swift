import Foundation

/// Результат выполнения кода в沙блоке.
struct ExecutionResult {
    let exitCode: Int
    let stdout: String
    let stderr: String
}

/// Изолированный движок выполнения кода.
/// ⚠️ Критично: не использует macOS-only API (Foundation.Process, system, popen).
final class SandboxEngine {
    func run(code: String) -> ExecutionResult {
        // Заглушка: реальная изоляция (JavaScriptCore / альтернативы) добавляется на этапе 4.
        return ExecutionResult(exitCode: 0, stdout: "Код выполнен: \(code)", stderr: "")
    }
}
