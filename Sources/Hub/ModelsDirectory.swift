import Foundation

/// Общее хранилище локальных `.gguf`-моделей: `Application Support/Models`.
enum ModelsDirectory {
    static var url: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Models", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    /// Установленные `.gguf`-модели (отсортированы по размеру, тяжелые сверху).
    static func installedModels() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return files
            .filter { $0.pathExtension.lowercased() == "gguf" }
            .sorted { size(of: $0) > size(of: $1) }
    }

    static func size(of fileURL: URL) -> Int64 {
        let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }

    /// Удаляет недокачанные/битые временные файлы.
    static func cleanupTemporaryFiles() {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) else { return }
        for item in items where item.pathExtension == "part" || item.pathExtension == "download" {
            try? fm.removeItem(at: item)
        }
    }
}

/// Форматирование размеров в человекочитаемом виде (МБ/ГБ).
enum SizeFormat {
    static func text(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    static func text(_ bytes: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: bytes), countStyle: .memory)
    }

    static func speed(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond > 0 else { return "—" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytesPerSecond), countStyle: .file) + "/с"
    }

    static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "—" }
        if seconds < 60 { return "\(Int(seconds.rounded())) с" }
        if seconds < 3600 { return "\(Int(seconds / 60)) мин \(Int(seconds.truncatingRemainder(dividingBy: 60))) с" }
        return String(format: "%.1f ч", seconds / 3600)
    }
}
