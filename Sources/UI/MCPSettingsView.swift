import SwiftUI

/// Настройка MCP-серверов: добавление ссылки, проверка подключения и удаление.
struct MCPSettingsView: View {
    @State private var servers: [MCPServerConfig] = MCPStore.load()
    @State private var name = ""
    @State private var url = ""
    @State private var apiKey = ""
    @State private var errorMessage: String?
    @State private var testResults: [UUID: String] = [:]
    @State private var testingIDs: Set<UUID> = []

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    addCard
                    listCard
                    noteCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("MCP-серверы")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { servers = MCPStore.load() }
    }

    private var addCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Добавить MCP-сервер", systemImage: "plus.circle.fill", tint: Theme.cyan)
            field("Название (необязательно)", text: $name, placeholder: "например, iPhone MCP")
            field("Ссылка для подключения", text: $url, placeholder: "http://192.168.1.10:3000/mcp")
            field("API-ключ / токен (необязательно)", text: $apiKey, placeholder: "Bearer token")
            if let errorMessage {
                InfoBanner(text: errorMessage, systemImage: "exclamationmark.triangle.fill", color: Theme.rose)
            }
            Button {
                addServer()
            } label: {
                Label("Добавить сервер", systemImage: "link.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(GradientButtonStyle(colors: [Theme.cyan, Theme.indigo]))
            .disabled(url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .card()
    }

    private var listCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Подключённые серверы", systemImage: "server.rack", tint: Theme.violet)
            if servers.isEmpty {
                Text("Пока ни одного MCP-сервера. Вставьте ссылку выше — агент сможет вызывать его инструменты.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            ForEach(servers) { server in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 10) {
                        GradientIcon(systemName: "server.rack", colors: [Theme.violet, Theme.cyan], size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(server.name)
                                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            Text(server.url)
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                            if !server.apiKey.isEmpty {
                                Label("Есть токен авторизации", systemImage: "key.fill")
                                    .font(.caption2)
                                    .foregroundColor(Theme.mint)
                            }
                        }
                        Spacer()
                    }
                    if let result = testResults[server.id] {
                        Text(result)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(result.hasPrefix("✓") ? Theme.mint : Theme.rose)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color(.tertiarySystemGroupedBackground))
                            )
                    }
                    HStack(spacing: 12) {
                        Button {
                            test(server)
                        } label: {
                            if testingIDs.contains(server.id) {
                                ProgressView().controlSize(.mini)
                            } else {
                                Label("Проверить", systemImage: "antenna.radiowaves.left.and.right")
                            }
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(Theme.indigo)
                        .disabled(testingIDs.contains(server.id))
                        Spacer()
                        Button(role: .destructive) {
                            delete(server)
                        } label: {
                            Label("Удалить", systemImage: "trash")
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(Theme.rose)
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(.tertiarySystemGroupedBackground))
                )
                if server.id != servers.last?.id {
                    Divider()
                }
            }
        }
        .card()
    }

    private var noteCard: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill").foregroundColor(Theme.cyan)
            Text("Поддерживается Streamable HTTP / JSON-RPC MCP (initialize → tools/list → tools/call). Агент сам увидит список инструментов сервера и сможет вызывать их через инструмент mcp_call. Для локальных серверов по http разрешены сетевые запросы.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 14)
    }

    private func field(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
            TextField(placeholder, text: text)
                .font(.system(.footnote, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(title.contains("Ссылка") ? .URL : .default)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.tertiarySystemGroupedBackground))
                )
        }
    }

    private func addServer() {
        errorMessage = nil
        let rawURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = URL(string: rawURL),
              let scheme = parsed.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = parsed.host, !host.isEmpty else {
            errorMessage = "Укажите корректную ссылку http(s), например http://192.168.1.10:3000/mcp"
            return
        }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let serverName = trimmedName.isEmpty ? (host + (parsed.port.map { ":\($0)" } ?? "")) : trimmedName
        let server = MCPServerConfig(
            name: serverName,
            url: rawURL,
            apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        MCPStore.add(server)
        servers = MCPStore.load()
        name = ""
        url = ""
        apiKey = ""
    }

    private func delete(_ server: MCPServerConfig) {
        MCPStore.remove(id: server.id)
        servers = MCPStore.load()
        testResults.removeValue(forKey: server.id)
    }

    private func test(_ server: MCPServerConfig) {
        testingIDs.insert(server.id)
        testResults[server.id] = nil
        Task {
            let result: String
            do {
                let tools = try await MCPClient.shared.listTools(config: server)
                if tools.isEmpty {
                    result = "✓ Соединение установлено, но сервер не вернул инструментов."
                } else {
                    let names = tools.map { $0.name }.joined(separator: ", ")
                    result = "✓ Доступно инструментов: \(tools.count)\n\(names)"
                }
            } catch {
                result = "✕ \(error.localizedDescription)"
            }
            await MainActor.run {
                testResults[server.id] = result
                testingIDs.remove(server.id)
            }
        }
    }
}

#Preview {
    NavigationStack {
        MCPSettingsView()
    }
}
