import Foundation
import Combine

/// Состояние активной загрузки модели.
struct DownloadProgressInfo: Equatable {
    var modelID: String
    var fileName: String
    var bytesDownloaded: Int64 = 0
    var totalBytes: Int64 = 0
    var progress: Double = 0
    var bytesPerSecond: Double = 0
    var etaSeconds: Double?
    var isPaused: Bool = false

    var canResume: Bool { bytesDownloaded > 0 || isPaused }
}

/// Менеджер скачивания `.gguf`-моделей с Hugging Face.
/// Использует `URLSessionDownloadTask` (стриминг на диск, без загрузки файла в память),
/// показывает прогресс/скорость/ETA и умеет ставить загрузку на паузу с докачкой.
final class HubManager: NSObject, ObservableObject {
    @Published var active: DownloadProgressInfo?
    @Published var lastError: String?
    @Published var installedModels: [URL] = []
    @Published var finishedFileName: String?

    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        config.timeoutIntervalForRequest = 30
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config, delegate: self, delegateQueue: .main)
    }()

    private var task: URLSessionDownloadTask?
    private var resumeData: Data?
    private var pendingRequestURL: URL?
    private var currentFileName: String?
    private var lastSampleDate = Date()
    private var lastSampleBytes: Int64 = 0
    private var smoothedSpeed: Double = 0

    override init() {
        super.init()
        ModelsDirectory.cleanupTemporaryFiles()
        refreshLocalModels()
    }

    // MARK: - Публичное API

    func refreshLocalModels() {
        installedModels = ModelsDirectory.installedModels()
    }

    func isInstalled(_ model: CatalogModel) -> Bool {
        installedModels.contains { $0.lastPathComponent == model.fileName }
    }

    func localURL(for model: CatalogModel) -> URL? {
        installedModels.first { $0.lastPathComponent == model.fileName }
    }

    /// Скачивает модель из каталога.
    func download(_ model: CatalogModel) {
        start(url: model.downloadURL, fileName: model.fileName, modelID: model.id)
    }

    /// Скачивает модель по произвольной прямой ссылке (например, из Hugging Face).
    func download(url: URL, fileName: String? = nil) {
        let name = fileName ?? url.lastPathComponent
        start(url: url, fileName: name, modelID: "custom:\(name)")
    }

    private func start(url: URL, fileName: String, modelID: String) {
        guard task == nil else { return }
        let cleanName = Self.sanitize(fileName)
        guard !cleanName.isEmpty else {
            lastError = "Некорректное имя файла модели"
            return
        }
        lastError = nil
        finishedFileName = nil
        resumeData = nil
        pendingRequestURL = url
        currentFileName = cleanName
        lastSampleDate = Date()
        lastSampleBytes = 0
        smoothedSpeed = 0
        active = DownloadProgressInfo(modelID: modelID, fileName: cleanName)

        var request = URLRequest(url: url)
        request.setValue("OpenContainer/0.1.7 (iOS)", forHTTPHeaderField: "User-Agent")
        let downloadTask = session.downloadTask(with: request)
        task = downloadTask
        downloadTask.resume()
    }

    /// Пауза с сохранением resume-data (продолжить можно кнопкой «Продолжить»).
    func pauseDownload() {
        guard let task else { return }
        task.cancel { [weak self] data in
            DispatchQueue.main.async {
                guard let self else { return }
                self.resumeData = data
                self.task = nil
                self.active?.isPaused = true
                self.active?.bytesPerSecond = 0
                self.active?.etaSeconds = nil
            }
        }
    }

    /// Продолжает приостановленную загрузку (докачка с места остановки).
    func resumeDownload() {
        guard task == nil, var info = active else { return }
        info.isPaused = false
        lastSampleDate = Date()
        lastSampleBytes = info.bytesDownloaded
        active = info
        lastError = nil

        if let data = resumeData {
            resumeData = nil
            let downloadTask = session.downloadTask(withResumeData: data)
            task = downloadTask
            downloadTask.resume()
        } else if let url = pendingRequestURL {
            var request = URLRequest(url: url)
            request.setValue("OpenContainer/0.1.7 (iOS)", forHTTPHeaderField: "User-Agent")
            let downloadTask = session.downloadTask(with: request)
            task = downloadTask
            downloadTask.resume()
        }
    }

    /// Полная отмена: удаляет временные данные и прогресс.
    func cancelDownload() {
        task?.cancel()
        task = nil
        resumeData = nil
        pendingRequestURL = nil
        currentFileName = nil
        active = nil
    }

    func deleteLocalModel(at url: URL) throws {
        try FileManager.default.removeItem(at: url)
        refreshLocalModels()
    }

    private static func sanitize(_ name: String) -> String {
        let base = (name as NSString).lastPathComponent
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.+"))
        let cleaned = base.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        return String(cleaned)
    }

    private func fail(_ message: String) {
        lastError = message
        active = nil
        task = nil
        resumeData = nil
    }
}

// MARK: - URLSessionDownloadDelegate

extension HubManager: URLSessionDownloadDelegate {
    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard var info = active else { return }
        let now = Date()
        let elapsed = now.timeIntervalSince(lastSampleDate)
        if elapsed >= 0.35 {
            let deltaBytes = max(0, totalBytesWritten - lastSampleBytes)
            let instant = Double(deltaBytes) / elapsed
            smoothedSpeed = smoothedSpeed == 0 ? instant : smoothedSpeed * 0.7 + instant * 0.3
            lastSampleDate = now
            lastSampleBytes = totalBytesWritten
        }

        info.bytesDownloaded = totalBytesWritten
        info.totalBytes = max(0, totalBytesExpectedToWrite)
        info.bytesPerSecond = smoothedSpeed
        if info.totalBytes > 0 {
            info.progress = min(1, max(0, Double(totalBytesWritten) / Double(info.totalBytes)))
            let remaining = Double(info.totalBytes - totalBytesWritten)
            info.etaSeconds = smoothedSpeed > 1024 ? remaining / smoothedSpeed : nil
        } else {
            info.progress = 0
            info.etaSeconds = nil
        }
        info.isPaused = false
        active = info
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let fileName = currentFileName else { return }

        if let response = downloadTask.response as? HTTPURLResponse,
           !(200..<300).contains(response.statusCode) {
            let hint = response.statusCode == 404 ? "файл не найден (404)" : "HTTP \(response.statusCode)"
            fail("Сервер вернул ошибку: \(hint)")
            return
        }

        let dir = ModelsDirectory.url
        let partURL = dir.appendingPathComponent(fileName + ".part")
        let finalURL = dir.appendingPathComponent(fileName)
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: partURL.path) { try fm.removeItem(at: partURL) }
            try fm.moveItem(at: location, to: partURL)
            guard Self.hasGGUFMagic(partURL) else {
                try? fm.removeItem(at: partURL)
                fail("Файл не является моделью GGUF (возможно, сервер вернул HTML-страницу)")
                return
            }
            if fm.fileExists(atPath: finalURL.path) { try fm.removeItem(at: finalURL) }
            try fm.moveItem(at: partURL, to: finalURL)
            finishedFileName = fileName
            refreshLocalModels()
        } catch {
            try? fm.removeItem(at: partURL)
            fail("Не удалось сохранить модель: \(error.localizedDescription)")
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else {
            // Успешное завершение (файл уже сохранён в didFinishDownloadingTo).
            self.task = nil
            resumeData = nil
            active = nil
            return
        }
        let nsError = error as NSError
        if let data = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
            // Сеть пропала — можно продолжить позже.
            resumeData = data
            self.task = nil
            active?.isPaused = true
            active?.bytesPerSecond = 0
            active?.etaSeconds = nil
            lastError = "Загрузка прервана: \(error.localizedDescription). Можно продолжить."
            return
        }
        if nsError.code == NSURLErrorCancelled && self.task == nil {
            // Отмена через cancelDownload() уже обработана.
            return
        }
        fail("Ошибка загрузки: \(error.localizedDescription)")
    }

    /// Проверка сигнатуры файла GGUF (первые 4 байта).
    static func hasGGUFMagic(_ url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        let magic = try? handle.read(upToCount: 4)
        return magic == Data([0x47, 0x47, 0x55, 0x46]) // "GGUF"
    }
}
