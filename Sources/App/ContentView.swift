import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Чат с ИИ") {
                    NavigationLink("Открыть чат") {
                        ChatView()
                    }
                }
                Section("Модели") {
                    NavigationLink("Список моделей (Hugging Face)") {
                        ModelsListView()
                    }
                }
                Section("Рабочие файлы") {
                    NavigationLink("Файловое хранилище") {
                        FileBrowserView()
                    }
                }
                Section("Настройки") {
                    NavigationLink("Настройки API") {
                        SettingsView()
                    }
                }
            }
            .navigationTitle("OpenContainer")
        }
    }
}

#Preview {
    ContentView()
}
