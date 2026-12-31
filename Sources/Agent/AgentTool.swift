import Foundation

/// Инструменты, доступные агенту.
enum AgentTool: String, CaseIterable, Codable {
    case createFile = "create_file"
    case editFile = "edit_file"
    case readFile = "read_file"
    case deleteFile = "delete_file"
    case listFiles = "list_files"
    case runSandbox = "run_sandbox"
    case analyzeFile = "analyze_file"
    case compileCode = "compile_code"
    case runTerminal = "run_terminal"
    case runCode = "run_code"
    case mcpCall = "mcp_call"

    /// Понятное пользователю название инструмента.
    var displayName: String {
        switch self {
        case .createFile: return "создание файла"
        case .editFile: return "изменение файла"
        case .readFile: return "чтение файла"
        case .deleteFile: return "удаление файла"
        case .listFiles: return "список файлов"
        case .runSandbox: return "JavaScript-песочница"
        case .analyzeFile: return "анализ файла"
        case .compileCode: return "проверка кода"
        case .runTerminal: return "терминал"
        case .runCode: return "запуск кода"
        case .mcpCall: return "MCP-инструмент"
        }
    }
}

/// Результат выполнения инструмента.
struct ToolResult: Codable {
    let tool: AgentTool
    let success: Bool
    let output: String
    let error: String?
}

/// Запрос на вызов инструмента (формат, понятный LLM).
struct ToolCall: Codable {
    let tool: AgentTool
    let arguments: [String: String]
}
