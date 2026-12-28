import SwiftUI

/// Настройки подключения к LLM-провайдеру.
struct SettingsView: View {
    @AppStorage("llmProviderType") private var providerType: String = "local"
    @AppStorage("openAIApiKey") private var apiKey: String = ""
    @AppStorage("openAIEndpoint") private var endpoint: String = "https://api.openai.com/v1/chat/completions"

    var body: some View {
        Form {
            Section("Провайдер") {
                Picker("Тип", selection: $providerType) {
                    Text("Локальный (.gguf)").tag("local")
                    Text("OpenAI-совместимый API").tag("remote")
                }
                .pickerStyle(.segmented)
            }

            if providerType == "remote" {
                Section("API") {
                    TextField("Endpoint URL", text: $endpoint)
                        .textFieldStyle(.roundedBorder)
                    SecureField("API ключ", text: $apiKey)
                        .textFieldStyle(.roundedBorder)
                }
            }

            Section("Информация") {
                Text("Версия приложения: 1.0.0")
                    .foregroundColor(.secondary)
                Text("Сборка: без кодсайна (ad-hoc)")
                    .foregroundColor(.secondary)
                    .font(.caption)
            }
        }
        .navigationTitle("Настройки")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}
