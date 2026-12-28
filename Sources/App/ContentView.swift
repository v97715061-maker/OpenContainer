import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Модели") {
                    NavigationLink("Чат с LLM") {
                        ChatView()
                    }
                    NavigationLink("Список моделей (Hub)") {
                        ModelsListView()
                    }
                }
                Section("Рабочие файлы") {
                    NavigationLink("Файловое хранилище") {
                        FilesView()
                    }
                }
            }
            .navigationTitle("OpenContainer")
        }
    }
}

struct ChatView: View {
    var body: some View {
        Text("Чат с LLM")
            .font(.title2)
            .navigationTitle("Чат")
    }
}

struct ModelsListView: View {
    var body: some View {
        Text("Модели Hugging Face")
            .font(.title2)
            .navigationTitle("Hub")
    }
}

struct FilesView: View {
    var body: some View {
        Text("Рабочие файлы")
            .font(.title2)
            .navigationTitle("Workspace")
    }
}

#Preview {
    ContentView()
}
