import Foundation

enum MCPError: LocalizedError {
    case badURL
    case http(Int, String)
    case rpc(String)
    case invalidResponse(String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "Некорректная ссылка MCP-сервера"
        case .http(let code, let body): return "MCP HTTP \(code): \(body.isEmpty ? "нет ответа" : String(body.prefix(300)))"
        case .rpc(let message): return "MCP ошибка: \(message)"
        case .invalidResponse(let text): return "MCP: не удалось разобрать ответ: \(String(text.prefix(200)))"
        }
    }
}

/// Клиент MCP (Model Context Protocol) поверх Streamable HTTP / JSON-RPC 2.0.
/// Поддерживает ответы в виде обычного JSON и SSE (`data: {...}`).
actor MCPClient {
    static let shared = MCPClient()

    private var sessions: [String: String] = [:]
    private var requestID = 0

    func listTools(config: MCPServerConfig) async throws -> [MCPToolInfo] {
        let session = try await ensureSession(config: config)
        let response = try await send(config: config, session: session, method: "tools/list", params: [:])
        if let error = Self.errorMessage(from: response) {
            throw MCPError.rpc(error)
        }
        guard let result = response["result"] as? [String: Any],
              let tools = result["tools"] as? [[String: Any]] else {
            return []
        }
        return tools.compactMap { tool in
            guard let name = tool["name"] as? String else { return nil }
            let description = (tool["description"] as? String) ?? ""
            return MCPToolInfo(name: name, description: description, server: config.name)
        }
    }

    func callTool(
        config: MCPServerConfig,
        tool: String,
        arguments: [String: Any]
    ) async throws -> String {
        let session = try await ensureSession(config: config)
        let params: [String: Any] = ["name": tool, "arguments": arguments]
        var response = try await send(config: config, session: session, method: "tools/call", params: params)
        if let httpError = response["__http"] as? String {
            // Возможно, сессия устарела — переинициализируем и повторяем один раз.
            sessions.removeValue(forKey: config.url)
            let fresh = try await ensureSession(config: config)
            response = try await send(config: config, session: fresh, method: "tools/call", params: params)
            if let code = response["__status"] as? Int, code == 400 || code == 404 {
                _ = httpError
            }
        }
        if let error = Self.errorMessage(from: response) {
            throw MCPError.rpc(error)
        }
        guard let result = response["result"] as? [String: Any] else {
            return Self.jsonString(response) ?? "MCP вернул пустой результат."
        }
        if let isError = result["isError"] as? Bool, isError {
            let text = Self.contentText(result) ?? "Инструмент MCP сообщил об ошибке."
            throw MCPError.rpc(text)
        }
        if let content = Self.contentText(result) {
            return content
        }
        return Self.jsonString(result) ?? "MCP вернул пустой результат."
    }

    // MARK: - JSON-RPC

    private func ensureSession(config: MCPServerConfig) async throws -> String? {
        if let existing = sessions[config.url] { return existing }
        let params: [String: Any] = [
            "protocolVersion": "2025-03-26",
            "capabilities": [String: Any](),
            "clientInfo": ["name": "OpenContainer", "version": "1.0"]
        ]
        let response = try await send(config: config, session: nil, method: "initialize", params: params)
        if let error = Self.errorMessage(from: response) {
            throw MCPError.rpc(error)
        }
        let session = response["__session"] as? String
        if let session { sessions[config.url] = session }
        // Уведомление о завершении инициализации (сервер может не отвечать).
        _ = try? await send(
            config: config,
            session: session,
            method: "notifications/initialized",
            params: [:],
            notification: true
        )
        return session
    }

    private func send(
        config: MCPServerConfig,
        session: String?,
        method: String,
        params: [String: Any],
        notification: Bool = false
    ) async throws -> [String: Any] {
        guard let url = URL(string: config.url.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            throw MCPError.badURL
        }
        requestID += 1
        var payload: [String: Any] = ["jsonrpc": "2.0", "method": method, "params": params]
        let currentID = requestID
        if !notification { payload["id"] = currentID }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        if let session { request.setValue(session, forHTTPHeaderField: "Mcp-Session-Id") }
        if !config.apiKey.isEmpty {
            request.setValue("Bearer \(config.apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        let sessionHeader = http?.value(forHTTPHeaderField: "Mcp-Session-Id")
        let text = String(decoding: data, as: UTF8.self)

        if notification {
            return ["__session": sessionHeader ?? session ?? ""]
        }
        if !(200...299).contains(status) {
            var result: [String: Any] = ["__http": text, "__status": status]
            if let parsed = Self.extractJSONObject(from: text, matching: currentID),
               let error = parsed["error"] as? [String: Any],
               let message = error["message"] as? String {
                result["error"] = ["message": message]
            } else {
                result["error"] = ["message": "HTTP \(status): \(text.isEmpty ? "нет ответа" : String(text.prefix(300)))"]
            }
            if let sessionHeader { result["__session"] = sessionHeader }
            return result
        }
        var parsed = Self.extractJSONObject(from: text, matching: currentID) ?? [:]
        if parsed.isEmpty && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parsed = [:]
        }
        if let sessionHeader { parsed["__session"] = sessionHeader }
        return parsed
    }

    // MARK: - Разбор ответа

    private static func extractJSONObject(from text: String, matching id: Int) -> [String: Any]? {
        let candidates: [[String: Any]] = {
            var objects: [[String: Any]] = []
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if let data = trimmed.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                objects.append(obj)
            }
            // SSE: строки вида `data: {...}` или несколько JSON-объектов подряд.
            for line in text.components(separatedBy: .newlines) {
                let trimmedLine = line.trimmingCharacters(in: .whitespaces)
                let payload: String
                if trimmedLine.hasPrefix("data:") {
                    payload = String(trimmedLine.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                } else if trimmedLine.hasPrefix("{") {
                    payload = trimmedLine
                } else {
                    continue
                }
                if let data = payload.data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    objects.append(obj)
                }
            }
            // Иногда SSE-событие разбито на несколько строк data: — склеиваем всё после data:.
            let dataLines = text.components(separatedBy: .newlines)
                .filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("data:") }
                .map { String($0.trimmingCharacters(in: .whitespaces).dropFirst(5)) }
            if !dataLines.isEmpty,
               let data = dataLines.joined(separator: "\n").data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                objects.append(obj)
            }
            return objects
        }()
        if let exact = candidates.first(where: { ($0["id"] as? Int) == id || ($0["id"] as? NSNumber)?.intValue == id }) {
            return exact
        }
        return candidates.last
    }

    private static func errorMessage(from response: [String: Any]) -> String? {
        if let error = response["error"] as? [String: Any] {
            return (error["message"] as? String) ?? jsonString(error) ?? "неизвестная ошибка"
        }
        if let error = response["error"] as? String { return error }
        return nil
    }

    private static func contentText(_ result: [String: Any]) -> String? {
        if let content = result["content"] as? [[String: Any]] {
            let parts = content.compactMap { item -> String? in
                if let text = item["text"] as? String { return text }
                if let resource = item["resource"] as? [String: Any], let text = resource["text"] as? String {
                    return text
                }
                return nil
            }
            if !parts.isEmpty { return parts.joined(separator: "\n") }
        }
        if let text = result["text"] as? String { return text }
        return nil
    }

    private static func jsonString(_ object: Any) -> String? {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }
}
