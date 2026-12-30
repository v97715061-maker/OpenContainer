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
    let date: Date
    let tool: AgentTool
    let title: String
    /// Команда/код/аргумент для показа в консоли агента.
    let detail: String
    let output: String
    let status: Status
    let isTerminal: Bool

    init(
        tool: AgentTool,
        title: String,
        detail: String,
        output: String,
        status: Status,
        isTerminal: Bool,
        date: Date = Date()
    ) {
        self.date = date
        self.tool = tool
        self.title = title
        self.detail = detail
        self.output = output
        self.status = status
        self.isTerminal = isTerminal
    }
}

/// Строка полной истории работы агента для консоли в чате.
struct AgentLogEntry: Identifiable, Equatable {
    enum Kind: String {
        case info, command, success, failure
    }

    let id = UUID()
    let date: Date
    let kind: Kind
    let text: String

    init(kind: Kind, text: String, date: Date = Date()) {
        self.kind = kind
        self.text = text
        self.date = date
    }
}

/// Полный результат одного запроса к агенту.
struct AgentResult {
    let text: String
    let events: [AgentEvent]
    let changes: [FileChange]
    let stats: GenerationStats
}
