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
