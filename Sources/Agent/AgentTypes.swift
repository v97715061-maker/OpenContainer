import Foundation

/// Тип изменения файла агентом.
enum FileChangeKind: String, Codable {
    case created, modified, deleted

    var title: String {
        switch self {
        case .created: return "создан"
        case .modified: return "изменён"
        case .deleted: return "удалён"
        }
    }
}

/// Изменение файла в рабочей области (попадает в итоговый отчёт).
struct FileChange: Identifiable, Equatable {
    let id = UUID()
    let path: String
    let kind: FileChangeKind
}

/// Событие работы агента: один вызов инструмента и его результат.
struct AgentEvent: Identifiable, Equatable {
    enum Status: String {
        case running, success, failure
    }

    let id = UUID()
    let tool: AgentTool
    let title: String
    /// Команда/код/аргумент для показа в терминальном окне.
    let detail: String
    let output: String
    let status: Status
    let isTerminal: Bool
}

/// Полный результат одного запроса к агенту.
struct AgentResult {
    let text: String
    let events: [AgentEvent]
    let changes: [FileChange]
    let stats: GenerationStats
}
