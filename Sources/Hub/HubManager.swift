import Foundation
import SwiftUI

/// Менеджер скачивания .gguf-моделей с Hugging Face.
@MainActor
final class HubManager: ObservableObject {
    @Published var isDownloading = false
    @Published var downloadProgress: Double = 0
    @Published var lastError: String?
    @Published var localModels: [URL] = []

    private let modelsDirectory: URL
    private let session = URLSession.shared
    private var currentTask: Task<Void, Never>?

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        modelsDirectory = appSupport.appendingPathComponent("OpenContainer/Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
        refreshLocalModels()
    }

    func refreshLocalModels() {
        localModels = (try? FileManager.default.contentsOfDirectory(at: modelsDirectory, includingPropertiesForKeys: nil)) ?? []
    }

    /// Скачивает модель по прямому resolve-URL с Hugging Face.
    func downloadModel(from url: URL) {
        guard !isDownloading else { return }
        isDownloading = true
        downloadProgress = 0
        lastError = nil

        currentTask = Task {
            do {
                let (tempURL, response) = try await session.download(from: url)
                guard let httpResponse = response as? HTTPURLResponse,
                      (200..<300).contains(httpResponse.statusCode) else {
                    throw HubError.invalidResponse
                }

                let destination = modelsDirectory.appendingPathComponent(url.lastPathComponent)
                try FileManager.default.moveItem(at: tempURL, to: destination)

                await MainActor.run {
                    self.downloadProgress = 1.0
                    self.refreshLocalModels()
                    self.isDownloading = false
                }
            } catch {
                await MainActor.run {
                    self.lastError = error.localizedDescription
                    self.isDownloading = false
                }
            }
        }
    }

    func cancelDownload() {
        currentTask?.cancel()
        currentTask = nil
        isDownloading = false
    }

    func deleteLocalModel(at url: URL) throws {
        try FileManager.default.removeItem(at: url)
        refreshLocalModels()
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
