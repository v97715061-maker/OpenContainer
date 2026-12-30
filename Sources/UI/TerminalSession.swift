import Foundation
import SwiftUI

/// Строка терминала.
struct TerminalLine: Identifiable {
    enum Kind { case command, output, error, system }
    let id = UUID()
    let kind: Kind
    let text: String
}

/// Состояние сессии встроенного Linux-терминала.
final class TerminalSession: ObservableObject {
    @Published var lines: [TerminalLine] = []
    @Published private(set) var prompt: String = "user@opencontainer:/$"
    private var historyCursor: Int?

    let shell = LinuxShell()

    init() {
        printBanner()
    }

    func printBanner() {
        lines.append(TerminalLine(
            kind: .system,
            text: "OpenContainer Linux 0.1.8 (sandbox) · aarch64\nВстроенный shell без Process/QEMU. Команда help покажет возможности."
        ))
    }

    func submit(_ raw: String) {
        let command = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty else { return }
        lines.append(TerminalLine(kind: .command, text: "\(shell.prompt) \(command)"))
        let output = shell.run(command)
        if output.shouldClear {
            lines.removeAll()
            printBanner()
        } else if !output.text.isEmpty {
            lines.append(TerminalLine(kind: output.exitCode == 0 ? .output : .error, text: output.text))
        }
        prompt = shell.prompt
        historyCursor = nil
    }

    func clear() {
        lines.removeAll()
        printBanner()
    }

    /// Предыдущая команда из истории (стрелка вверх).
    func previousHistory() -> String? {
        let history = shell.history
        guard !history.isEmpty else { return nil }
        if let cursor = historyCursor {
            let next = max(0, cursor - 1)
            historyCursor = next
            return history[next]
        }
        historyCursor = history.count - 1
        return history.last
    }

    /// Следующая команда из истории (стрелка вниз).
    func nextHistory() -> String? {
        let history = shell.history
        guard let cursor = historyCursor else { return nil }
        let next = cursor + 1
        if next >= history.count {
            historyCursor = nil
            return ""
        }
        historyCursor = next
        return history[next]
    }
}
