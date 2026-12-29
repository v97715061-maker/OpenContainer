import Foundation

/// Фабрика провайдера LLM по текущим настройкам пользователя.
enum ProviderFactory {
    static let providerTypeKey = "llmProviderType"
    static let endpointKey = "openAIEndpoint"
    static let apiKeyKey = "openAIApiKey"
    static let remoteModelKey = "remoteModelName"
    static let selectedModelPathKey = "selectedModelPath"

    static var isRemote: Bool {
        UserDefaults.standard.string(forKey: providerTypeKey) == "remote"
    }

    static var remoteModelName: String {
        let name = UserDefaults.standard.string(forKey: remoteModelKey) ?? ""
        return name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "gpt-4o-mini" : name
    }

    static var remoteEndpoint: String {
        let value = UserDefaults.standard.string(forKey: endpointKey) ?? ""
        return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "https://api.openai.com/v1/chat/completions"
            : value
    }

    /// Активная локальная модель: выбранная пользователем, иначе рекомендованная из установленных.
    static func activeLocalModel() -> URL? {
        let installed = ModelsDirectory.installedModels()
        guard !installed.isEmpty else { return nil }

        if let savedPath = UserDefaults.standard.string(forKey: selectedModelPathKey),
           installed.contains(where: { $0.path == savedPath }) {
            return URL(fileURLWithPath: savedPath)
        }

        let profile = DeviceProfile.current()
        if let recommended = profile.recommendedModel,
           let url = installed.first(where: { $0.lastPathComponent == recommended.fileName }) {
            return url
        }
        if let fitting = installed.first(where: { DeviceProfile.requiredMemory(for: catalogOrGuess($0)) <= profile.memoryBudget }) {
            return fitting
        }
        return installed.last
    }

    /// Название активной модели для отображения в интерфейсе.
    static var activeModelTitle: String {
        if isRemote {
            return remoteModelName
        }
        return activeLocalModel()?.lastPathComponent ?? "Модель не выбрана"
    }

    /// Создаёт провайдер согласно настройкам (локальный GGUF или удалённый API).
    static func makeProvider(cancellation: CancellationFlag? = nil) throws -> LLMProvider {
        if isRemote {
            let endpointString = remoteEndpoint
            guard let url = URL(string: endpointString), url.scheme != nil else {
                throw ProviderFactoryError.invalidEndpoint
            }
            let key = UserDefaults.standard.string(forKey: apiKeyKey)
            return OpenAICompatibleProvider(name: remoteModelName, apiEndpoint: url, apiKey: key)
        }

        guard let modelURL = activeLocalModel() else {
            throw LLMProviderError.noLocalModel
        }
        return LocalLlamaProvider(
            name: modelURL.lastPathComponent,
            modelURL: modelURL,
            cancellation: cancellation
        )
    }

    /// Сохраняет выбранную пользователем локальную модель.
    static func selectLocalModel(_ url: URL) {
        UserDefaults.standard.set(url.path, forKey: selectedModelPathKey)
    }

    private static func catalogOrGuess(_ url: URL) -> CatalogModel {
        if let known = ModelCatalog.model(for: url) { return known }
        return CatalogModel(
            id: url.lastPathComponent, name: url.lastPathComponent, family: "Custom", params: "?",
            fileName: url.lastPathComponent, repo: "", sizeBytes: ModelsDirectory.size(of: url), summary: ""
        )
    }
}

enum ProviderFactoryError: Error, LocalizedError {
    case invalidEndpoint

    var errorDescription: String? {
        switch self {
        case .invalidEndpoint:
            return "Некорректный URL API. Проверьте настройки подключения."
        }
    }
}
