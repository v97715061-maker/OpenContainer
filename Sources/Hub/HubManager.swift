import Foundation

/// Менеджер скачивания .gguf-моделей с Hugging Face.
final class HubManager {
    private let modelsDirectory: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        modelsDirectory = appSupport.appendingPathComponent("OpenContainer/Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
    }

    func listLocalModels() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: modelsDirectory, includingPropertiesForKeys: nil)) ?? []
    }

    func downloadModel(from url: URL) async throws -> URL {
        // Заглушка: реальная загрузка через URLSession / API Hugging Face добавляется на этапе 4.
        let destination = modelsDirectory.appendingPathComponent(url.lastPathComponent)
        try "Заглушка модели".write(to: destination, atomically: true, encoding: .utf8)
        return destination
    }
}
