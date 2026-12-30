import Foundation

/// Менеджер рабочей области пользователя.
///
/// По умолчанию файлы лежат в `Documents/Workspace`. Пользователь может выбрать
/// любую папку в приложении «Файлы» (через `UIDocumentPickerViewController`) —
/// доступ сохраняется между запусками через security-scoped bookmark.
enum WorkspaceManager {
    static let bookmarkKey = "workspaceFolderBookmark"

    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    /// Стандартная рабочая папка внутри песочницы приложения.
    static var defaultWorkspaceURL: URL {
        let url = documentsDirectory.appendingPathComponent("Workspace", isDirectory: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    static var isUsingCustomFolder: Bool {
        UserDefaults.standard.data(forKey: bookmarkKey) != nil
    }

    /// Текущий корень рабочей области: выбранная в «Файлах» папка или `Documents/Workspace`.
    static var currentRoot: URL {
        if let bookmarked = resolveBookmark() {
            return bookmarked
        }
        return defaultWorkspaceURL
    }

    static var currentRootName: String {
        currentRoot.lastPathComponent
    }

    static func resolveBookmark() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            return nil
        }
        _ = url.startAccessingSecurityScopedResource()
        if isStale {
            let fresh = (try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil))
                ?? (try? url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil))
            if let fresh {
                UserDefaults.standard.set(fresh, forKey: bookmarkKey)
            }
        }
        return url
    }

    /// Сохраняет выбранную в «Файлах» папку как рабочую область.
    @discardableResult
    static func setRoot(_ url: URL) -> Bool {
        let didAccess = url.startAccessingSecurityScopedResource()
        do {
            let isDirectory = try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory ?? false
            guard isDirectory else {
                if didAccess { url.stopAccessingSecurityScopedResource() }
                return false
            }
            let data: Data
            do {
                data = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            } catch {
                data = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
            }
            UserDefaults.standard.set(data, forKey: bookmarkKey)
            return true
        } catch {
            if didAccess { url.stopAccessingSecurityScopedResource() }
            return false
        }
    }

    /// Делает временную копию файла для сохранения в приложение «Файлы».
    static func makeExportCopy(of source: URL) throws -> (url: URL, directory: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OpenContainerExport-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let destination = directory.appendingPathComponent(source.lastPathComponent)
            let didAccess = source.startAccessingSecurityScopedResource()
            defer { if didAccess { source.stopAccessingSecurityScopedResource() } }
            try FileManager.default.copyItem(at: source, to: destination)
            return (destination, directory)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            throw error
        }
    }

    static func cleanupExportCopy(directory: URL) {
        try? FileManager.default.removeItem(at: directory)
    }

    static func resetRoot() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
    }

    /// Безопасно преобразует относительный путь (в т.ч. с `/`) в URL внутри рабочей области.
    /// Компоненты `..` и абсолютные пути игнорируются, чтобы нельзя было выйти за пределы корня.
    static func resolve(relativePath path: String) -> URL {
        let parts = path.split(separator: "/").map(String.init).filter { !$0.isEmpty && $0 != "." && $0 != ".." }
        return parts.reduce(currentRoot) { $0.appendingPathComponent($1) }
    }

    /// Список файлов и папок в корне рабочей области.
    static func listFiles() throws -> [URL] {
        try listDirectory(at: currentRoot)
    }

    /// Список файлов и папок в указанной папке.
    static func listDirectory(at url: URL) throws -> [URL] {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            if url.standardizedFileURL == currentRoot.standardizedFileURL {
                try? fm.createDirectory(at: url, withIntermediateDirectories: true)
                return []
            }
            throw CocoaError(.fileNoSuchFile)
        }
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
        return try fm.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        )
    }

    /// Рекурсивный список файлов (относительные пути) для агента и терминала.
    static func listFilesRecursive() throws -> [String] {
        let root = currentRoot.standardizedFileURL.path
        guard let enumerator = FileManager.default.enumerator(
            at: currentRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        var result: [String] = []
        for case let url as URL in enumerator {
            guard let isDirectory = try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory else { continue }
            let full = url.standardizedFileURL.path
            var relative = full.hasPrefix(root) ? String(full.dropFirst(root.count)) : url.lastPathComponent
            if relative.hasPrefix("/") { relative.removeFirst() }
            result.append(isDirectory ? relative + "/" : relative)
        }
        return result.sorted()
    }

    static func isDirectory(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey])
        return values?.isDirectory ?? false
    }

    static func readFile(at url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    static func writeFile(named fileName: String, content: String) throws {
        try writeFile(at: resolve(relativePath: fileName), content: content)
    }

    static func writeFile(at url: URL, content: String) throws {
        let dir = url.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    static func deleteFile(at url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }

    static func createDirectory(named name: String) throws {
        let url = resolve(relativePath: name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }
}
