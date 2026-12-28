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

/// Экран списка моделей.
struct ModelsListView: View {
    @State private var models: [AIModel] = [
        AIModel(name: "Llama-3.1-8B", source: .local, isLocal: false, sizeMB: 4600),
        AIModel(name: "Qwen2.5-7B", source: .local, isLocal: false, sizeMB: 4200),
        AIModel(name: "GPT-4o", source: .openAICompatible, isLocal: true),
    ]

    var body: some View {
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
                        // Заглушка: интеграция с HubManager добавляется через зависимость.
                    }
                    .buttonStyle(.bordered)
                    .font(.caption)
                }
            }
            .padding(.vertical, 4)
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
