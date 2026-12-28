import SwiftUI

/// Модель LLM-модели.
struct AIModel: Identifiable {
    let id = UUID()
    let name: String
    let source: Source
    var isLocal: Bool
    var sizeMB: Int64?
    var url: URL?

    enum Source: String, CaseIterable {
        case local = "Локальная"
        case huggingFace = "Hugging Face"
        case openAICompatible = "OpenAI-совместимый API"
    }
}

/// Экран списка моделей с возможностью скачивания из Hugging Face.
struct ModelsListView: View {
    @StateObject private var hub = HubManager()
    @State private var models: [AIModel] = [
        AIModel(name: "Llama-3.1-8B", source: .local, isLocal: false, sizeMB: 4600),
        AIModel(name: "Qwen2.5-7B", source: .local, isLocal: false, sizeMB: 4200),
        AIModel(name: "GPT-4o", source: .openAICompatible, isLocal: true),
    ]
    @State private var hfUrlInput = ""

    var body: some View {
        VStack(spacing: 0) {
            List(models) { model in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(model.name)
                            .font(.headline)
                        Spacer()
                        Text(model.source.rawValue)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(model.isLocal ? Color.green.opacity(0.2) : Color.blue.opacity(0.2))
                            .foregroundColor(model.isLocal ? .green : .blue)
                            .cornerRadius(4)
                    }

                    if let sizeMB = model.sizeMB {
                        Text("Размер: \(sizeMB) МБ")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }

                    if !model.isLocal {
                        Button("Скачать") {
                            // Заглушка: интеграция с HubManager для URL-моделей.
                        }
                        .buttonStyle(.bordered)
                        .font(.caption)
                    }
                }
                .padding(.vertical, 4)
            }

            // Локальные модели из Hub
            Section("Локальные модели (Application Support/Models)") {
                if hub.localModels.isEmpty {
                    Text("Локальных моделей нет")
                        .foregroundColor(.secondary)
                        .font(.caption)
                } else {
                    ForEach(hub.localModels, id: \.path) { url in
                        HStack {
                            Text(url.lastPathComponent)
                            Spacer()
                            Button("Удалить") {
                                try? hub.deleteLocalModel(at: url)
                            }
                            .foregroundColor(.red)
                            .font(.caption)
                        }
                    }
                }
            }

            // Скачивание из Hugging Face
            Section("Скачать из Hugging Face") {
                HStack {
                    TextField("https://huggingface.co/.../resolve/main/model.gguf", text: $hfUrlInput)
                        .textFieldStyle(.roundedBorder)
                    Button("Скачать") {
                        if let url = URL(string: hfUrlInput), !hfUrlInput.isEmpty {
                            hub.downloadModel(from: url)
                            hfUrlInput = ""
                        }
                    }
                    .disabled(hfUrlInput.isEmpty || hub.isDownloading)
                    .buttonStyle(.borderedProminent)
                }

                if hub.isDownloading {
                    VStack {
                        ProgressView("Скачивание…", value: hub.downloadProgress, total: 1.0)
                            .padding()
                        Button("Отменить") {
                            hub.cancelDownload()
                        }
                        .font(.caption)
                        .foregroundColor(.red)
                    }
                }

                if let error = hub.lastError {
                    Text("Ошибка: \(error)")
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }
        }
        .navigationTitle("Модели")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        ModelsListView()
    }
}
