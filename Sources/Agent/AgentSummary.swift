import Foundation

extension AgentLoop {
    /// Добавляет к ответу модели итоговый отчёт: что сделано и какие файлы изменились.
    static func composeFinalText(_ text: String, events: [AgentEvent], changes: [FileChange]) -> String {
        var parts: [String] = []
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.isEmpty { parts.append(cleaned) }

        var summaryLines: [String] = []
        if !changes.isEmpty {
            summaryLines.append("**Файлы:**")
            var order: [String] = []
            var kinds: [String: FileChangeKind] = [:]
            for change in changes {
                if kinds[change.path] == nil { order.append(change.path) }
                kinds[change.path] = change.kind
            }
            for path in order {
                guard let kind = kinds[path] else { continue }
                let icon: String
                switch kind {
                case .created: icon = "＋"
                case .modified: icon = "✎"
                case .deleted: icon = "✕"
                }
                summaryLines.append("- \(icon) `\(path)` — \(kind.title)")
            }
        }

        // Группируем одинаковые проверки среды: «JavaScript-песочница (ошибка) ×2».
        var environmentOrder: [String] = []
        var environmentCounts: [String: Int] = [:]
        for event in events where event.isTerminal {
            let state = event.status == .success ? "успешно" : "ошибка"
            let label = "\(event.tool.displayName) (\(state))"
            if environmentCounts[label] == nil { environmentOrder.append(label) }
            environmentCounts[label, default: 0] += 1
        }
        if !environmentOrder.isEmpty {
            let described = environmentOrder.map { label -> String in
                let count = environmentCounts[label] ?? 1
                return count > 1 ? "\(label) ×\(count)" : label
            }
            summaryLines.append("**Проверено через среду:** " + described.joined(separator: ", "))
        }

        if !summaryLines.isEmpty {
            if !parts.isEmpty { parts.append("") }
            parts.append(summaryLines.joined(separator: "\n"))
        }
        return parts.joined(separator: "\n")
    }

    /// Короткое описание аргумента вызова для строки «Сейчас: …» в консоли.
    static func statusPreview(for call: ToolCall) -> String {
        let raw = call.arguments["filename"]
            ?? call.arguments["command"]
            ?? call.arguments["code"]
            ?? ""
        let firstLine = raw.components(separatedBy: .newlines).first ?? raw
        let trimmed = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count > 44 ? String(trimmed.prefix(44)) + "…" : trimmed
    }

    /// Сигнатура вызова для защиты от бесконечного повтора одного и того же сбоя.
    static func failureSignature(for call: ToolCall) -> String {
        let arguments = call.arguments.keys.sorted().map { key in
            "\(key)=\(call.arguments[key] ?? "")"
        }.joined(separator: "\u{1E}")
        return call.tool.rawValue + "|" + arguments
    }
}
