import Foundation

/// Интеграция MCP в агента: обзор доступных инструментов и выполнение `mcp_call`.
enum MCPManager {
    /// Текстовое описание подключённых серверов и их инструментов для системного промпта.
    static func summary() async -> String {
        let configs = MCPStore.load()
        guard !configs.isEmpty else { return "" }
        var lines: [String] = []
        for config in configs {
            lines.append("Сервер: \"\(config.name)\" (\(config.url))")
            do {
                let tools = try await MCPClient.shared.listTools(config: config)
                if tools.isEmpty {
                    lines.append("  инструментов нет")
                } else {
                    for tool in tools {
                        let description = tool.description.replacingOccurrences(of: "\n", with: " ")
                        lines.append("  - \(tool.name): \(String(description.prefix(160)))")
                    }
                }
            } catch {
                lines.append("  недоступен: \(error.localizedDescription)")
            }
        }
        return lines.joined(separator: "\n")
    }

    static func execute(_ call: ToolCall) async -> ToolExecution {
        let serverQuery = (call.arguments["server"] ?? call.arguments["server_name"] ?? call.arguments["url"] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let toolName = (call.arguments["tool"] ?? call.arguments["name"] ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let detailArguments = call.arguments["arguments"] ?? call.arguments["args"] ?? call.arguments["params"] ?? "{}"

        guard !toolName.isEmpty else {
            return failure(title: "MCP: не указан инструмент", detail: "", result: "Ошибка: укажите tool и server для mcp_call")
        }
        let configs = MCPStore.load()
        guard let config = selectConfig(query: serverQuery, configs: configs) else {
            let names = configs.map { $0.name }.joined(separator: ", ")
            return failure(
                title: "MCP: сервер не найден",
                detail: serverQuery,
                result: "Ошибка: MCP-сервер «\(serverQuery)» не найден. Подключённые серверы: \(names.isEmpty ? "нет" : names). Добавьте сервер в Настройки → MCP."
            )
        }
        let arguments = parseArguments(detailArguments)
        let detail = "$ mcp \(config.name)/\(toolName) \(detailArguments)"
        do {
            let output = try await MCPClient.shared.callTool(config: config, tool: toolName, arguments: arguments)
            let text = output.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "(пустой ответ)" : output
            return ToolExecution(
                result: "MCP \(config.name)/\(toolName): \(text)",
                event: AgentEvent(
                    tool: .mcpCall,
                    title: "MCP: \(config.name) / \(toolName)",
                    detail: detail,
                    output: String(text.prefix(4000)),
                    status: .success,
                    isTerminal: true
                ),
                change: nil
            )
        } catch {
            return failure(title: "MCP: \(config.name) / \(toolName)", detail: detail, result: "Ошибка MCP: \(error.localizedDescription)")
        }
    }

    private static func selectConfig(query: String, configs: [MCPServerConfig]) -> MCPServerConfig? {
        if query.isEmpty {
            return configs.count == 1 ? configs.first : nil
        }
        let lower = query.lowercased()
        if let exact = configs.first(where: { $0.name.lowercased() == lower || $0.url.lowercased() == lower }) {
            return exact
        }
        if let partial = configs.first(where: { $0.name.lowercased().contains(lower) || lower.contains($0.name.lowercased()) }) {
            return partial
        }
        if let byURL = configs.first(where: { $0.url.lowercased().contains(lower) || lower.contains($0.url.lowercased()) }) {
            return byURL
        }
        return configs.count == 1 ? configs.first : nil
    }

    private static func parseArguments(_ raw: String) -> [String: Any] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return [:] }
        if let data = trimmed.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return object
        }
        return ["input": raw]
    }

    private static func failure(title: String, detail: String, result: String) -> ToolExecution {
        ToolExecution(
            result: result,
            event: AgentEvent(
                tool: .mcpCall,
                title: title,
                detail: detail,
                output: String(result.prefix(2000)),
                status: .failure,
                isTerminal: true
            ),
            change: nil
        )
    }
}
