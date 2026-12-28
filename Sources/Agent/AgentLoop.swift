import Foundation

/// Инструменты, доступные агенту.
enum AgentTool: String, CaseIterable {
    case createFile = "create_file"
    case editFile = "edit_file"
    case readFile = "read_file"
    case deleteFile = "delete_file"
    case listFiles = "list_files"
    case runSandbox = "run_sandbox"
}

/// Цикл агента: принимает запрос, выбирает инструмент и выполняет его.
final class AgentLoop {
    private let llmProvider: LLMProvider
    private let workspace: WorkspaceManager.Type
    private let sandbox: SandboxEngine

    init(llmProvider: LLMProvider, workspace: WorkspaceManager.Type = WorkspaceManager.self, sandbox: SandboxEngine = SandboxEngine()) {
        self.llmProvider = llmProvider
        self.workspace = workspace
        self.sandbox = sandbox
    }

    func handleRequest(_ request: String) async throws -> String {
        // Заглушка: полноценный цикл с выбором инструментов через LLM добавляется на этапе 3.
        let response = try await llmProvider.generate(prompt: request)
        return response
    }
}
