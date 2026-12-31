import Foundation

/// Подключённый пользователем MCP-сервер.
struct MCPServerConfig: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var url: String
    var apiKey: String = ""
}

/// Описание инструмента, полученное от MCP-сервера.
struct MCPToolInfo: Codable, Equatable {
    let name: String
    let description: String
    let server: String
}

/// Хранилище MCP-серверов в UserDefaults.
enum MCPStore {
    static let key = "mcpServers"

    static func load() -> [MCPServerConfig] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let servers = try? JSONDecoder().decode([MCPServerConfig].self, from: data) else {
            return []
        }
        return servers
    }

    static func save(_ servers: [MCPServerConfig]) {
        if let data = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func add(_ server: MCPServerConfig) {
        var servers = load()
        servers.append(server)
        save(servers)
    }

    static func remove(id: UUID) {
        save(load().filter { $0.id != id })
    }
}
