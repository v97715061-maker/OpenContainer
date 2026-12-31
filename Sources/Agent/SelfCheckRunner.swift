import Foundation
import SwiftUI

/// Один шаг самопроверки приложения.
struct SelfCheckStep: Identifiable {
    enum State {
        case pending, running, passed, failed
    }

    let id = UUID()
    let title: String
    let icon: String
    var detail: String = ""
    var state: State = .pending
}

/// Быстрая самопроверка сборки: создание кода и файла, чтение, анализ,
/// изменение, запуск в среде, терминал, список файлов и удаление.
@MainActor
final class SelfCheckModel: ObservableObject {
    @Published var steps: [SelfCheckStep]
    @Published var isRunning = false
    @Published var finished = false
    @Published var summary = ""

    private let executor = AgentToolExecutor()
    private let folder = "_selfcheck"
    private let fileName = "_selfcheck/check.js"

    private let initialCode = "console.log('selfcheck', 2 + 2);\n"
    private let updatedCode = "console.log('selfcheck-updated', 3 * 3);\n"

    init() {
        steps = Self.defaultSteps()
    }

    static func defaultSteps() -> [SelfCheckStep] {
        [
            SelfCheckStep(title: "Создать файл с кодом", icon: "doc.badge.plus"),
            SelfCheckStep(title: "Прочитать созданный файл", icon: "doc.text"),
            SelfCheckStep(title: "Проанализировать файл", icon: "magnifyingglass"),
            SelfCheckStep(title: "Изменить файл", icon: "pencil"),
            SelfCheckStep(title: "Проверить JavaScript-код", icon: "checkmark.seal"),
            SelfCheckStep(title: "Запустить песочницу JavaScript", icon: "curlybraces"),
            SelfCheckStep(title: "Прочитать файл в терминале", icon: "terminal"),
            SelfCheckStep(title: "Показать список файлов", icon: "folder"),
            SelfCheckStep(title: "Удалить тестовый файл", icon: "trash")
        ]
    }

    func run() {
        guard !isRunning else { return }
        steps = Self.defaultSteps()
        isRunning = true
        finished = false
        summary = ""
        Task { @MainActor in
            await performAll()
            cleanupDirectory()
            isRunning = false
            finished = true
            let passed = steps.filter { $0.state == .passed }.count
            let failed = steps.filter { $0.state == .failed }.count
            if failed == 0 {
                summary = "Все проверки пройдены: \(passed) из \(steps.count)"
            } else {
                summary = "Пройдено \(passed) из \(steps.count), ошибок: \(failed)"
            }
        }
    }

    private func performAll() async {
        await runStep(0) { [self] in
            let execution = executor.execute(makeCall(.createFile, [
                "filename": fileName,
                "content": initialCode
            ]))
            let ok = execution.event.status == .success
            return (ok, execution.event.output)
        }

        await runStep(1) { [self] in
            let execution = executor.execute(makeCall(.readFile, ["filename": fileName]))
            let content = execution.event.output
            let ok = execution.event.status == .success && content.contains("selfcheck")
            return (ok, ok ? "Файл прочитан, содержимое совпадает." : "Ошибка чтения: \(content)")
        }

        await runStep(2) { [self] in
            let execution = executor.execute(makeCall(.analyzeFile, ["filename": fileName]))
            let output = execution.event.output
            let ok = execution.event.status == .success && output.contains("Проблем не выявлено")
            return (ok, ok ? "Анализ выполнен, проблем не найдено." : output)
        }

        await runStep(3) { [self] in
            let execution = executor.execute(makeCall(.editFile, [
                "filename": fileName,
                "content": updatedCode
            ]))
            let url = WorkspaceManager.resolve(relativePath: fileName)
            let saved = (try? WorkspaceManager.readFile(at: url)) ?? ""
            let ok = execution.event.status == .success && saved.contains("selfcheck-updated")
            return (ok, ok ? "Файл изменён и сохранён." : execution.event.output)
        }

        await runStep(4) { [self] in
            let execution = executor.execute(makeCall(.compileCode, ["code": updatedCode]))
            let output = execution.event.output
            let ok = execution.event.status == .success && output.contains("selfcheck-updated")
            return (ok, ok ? "Код выполнен: \(firstLine(output))" : "Ошибка выполнения: \(output)")
        }

        await runStep(5) { [self] in
            let execution = executor.execute(makeCall(.runSandbox, [
                "code": "console.log('sandbox-ok', 6 * 7);"
            ]))
            let output = execution.event.output
            let ok = execution.event.status == .success && output.contains("42")
            return (ok, ok ? "Песочница вернула: \(firstLine(output))" : "Ошибка песочницы: \(output)")
        }

        await runStep(6) { [self] in
            let execution = executor.execute(makeCall(.runTerminal, [
                "command": "cat \(fileName)"
            ]))
            let output = execution.event.output
            let ok = execution.event.status == .success && output.contains("selfcheck-updated")
            return (ok, ok ? "Терминал прочитал файл." : "Ошибка терминала: \(output)")
        }

        await runStep(7) { [self] in
            let execution = executor.execute(makeCall(.listFiles, [:]))
            let output = execution.event.output
            let ok = execution.event.status == .success && output.contains("_selfcheck/check.js")
            return (ok, ok ? "Тестовый файл виден в списке." : "Файл не найден в списке: \(output)")
        }

        await runStep(8) { [self] in
            let execution = executor.execute(makeCall(.runCode, [
                "code": "print('py-selfcheck', 3 * 7)",
                "language": "python"
            ]))
            let output = execution.event.output
            let ok = execution.event.status == .success && output.contains("py-selfcheck 21")
            return (ok, ok ? "Python ???????? ???: \(firstLine(output))" : "?????? Python: \(output)")
        }

        await runStep(9) { [self] in
            let pyFile = "_selfcheck/check.py"
            _ = executor.execute(makeCall(.createFile, [
                "filename": pyFile,
                "content": "def mul(a, b):\n    return a * b\nprint('py-file', mul(6, 7))\n"
            ]))
            let execution = executor.execute(makeCall(.runCode, ["filename": pyFile]))
            let output = execution.event.output
            _ = executor.execute(makeCall(.deleteFile, ["filename": pyFile]))
            let ok = execution.event.status == .success && output.contains("py-file 42")
            return (ok, ok ? "Python-???? ????????: \(firstLine(output))" : "?????? ??????? Python-?????: \(output)")
        }

        await runStep(10) { [self] in
            let execution = executor.execute(makeCall(.deleteFile, ["filename": fileName]))
            let url = WorkspaceManager.resolve(relativePath: fileName)
            let gone = !FileManager.default.fileExists(atPath: url.path)
            let ok = execution.event.status == .success && gone
            return (ok, ok ? "Тестовый файл удалён." : execution.event.output)
        }
    }

    private func runStep(_ index: Int, _ body: () -> (Bool, String)) async {
        guard steps.indices.contains(index) else { return }
        steps[index].state = .running
        await Task.yield()
        let (ok, detail) = body()
        steps[index].state = ok ? .passed : .failed
        steps[index].detail = detail
    }

    private func makeCall(_ tool: AgentTool, _ arguments: [String: String]) -> ToolCall {
        ToolCall(tool: tool, arguments: arguments)
    }

    private func firstLine(_ text: String) -> String {
        let line = text.components(separatedBy: .newlines).first ?? text
        return line.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func cleanupDirectory() {
        let directory = WorkspaceManager.resolve(relativePath: folder)
        if FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}
