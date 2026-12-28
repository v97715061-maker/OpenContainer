import Foundation

/// Менеджер скачивания .gguf-моделей с Hugging Face.
final class HubManager {
    private let modelsDirectory: URL
    private let session = URLSession.shared

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        modelsDirectory = appSupport.appendingPathComponent("OpenContainer/Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
    }

    var localModels: [URL] {
        (try? FileManager.default.contentsOfDirectory(at: modelsDirectory, includingPropertiesForKeys: nil)) ?? []
    }

    /// Скачивает модель по URL (Hugging Face resolve URL) и сохраняет локально.
    func downloadModel(from url: URL, progress: @escaping (Double) -> Void = { _ in }) async throws -> URL {
        let destination = modelsDirectory.appendingPathComponent(url.lastPathComponent)

        let (tempURL, response) = try await session.download(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200..<300).contains(httpResponse.statusCode) else {
            throw HubError.invalidResponse
        }

        try FileManager.default.moveItem(at: tempURL, to: destination)
        progress(1.0)
        return destination
    }

    func deleteLocalModel(at url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }
}

enum HubError: Error, LocalizedError {
    case invalidResponse
    case fileNotFound

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Неверный ответ от сервера моделей"
        case .fileNotFound: return "Модель не найдена локально"
        }
    }
}
