import Foundation

/// Запись файловой системы для команд `ls` / `find`.
struct ShellEntry {
    let name: String
    let isDirectory: Bool
    let size: Int64
}

/// Виртуальная файловая система Linux-окружения.
/// Корень `/` отображается на текущую рабочую область пользователя
/// (`Documents/Workspace` или папку, выбранную в «Файлах»).
final class ShellFS {
    var root: URL { WorkspaceManager.currentRoot }

    /// Нормализует путь относительно текущей директории, не выпуская за пределы `/`.
    static func normalize(_ path: String, cwd: String) -> String {
        var raw = path
        if raw == "~" {
            raw = "/"
        } else if raw.hasPrefix("~/") {
            raw = "/" + raw.dropFirst(2)
        }
        var stack: [String] = raw.hasPrefix("/") ? [] : cwd.split(separator: "/").map(String.init)
        for component in raw.split(separator: "/") {
            let part = String(component)
            if part.isEmpty || part == "." { continue }
            if part == ".." {
                if !stack.isEmpty { stack.removeLast() }
                continue
            }
            stack.append(part)
        }
        return "/" + stack.joined(separator: "/")
    }

    func url(for virtualPath: String, cwd: String = "/") -> URL {
        let normalized = Self.normalize(virtualPath, cwd: cwd)
        let parts = normalized.split(separator: "/").map(String.init)
        return parts.reduce(root) { $0.appendingPathComponent($1) }
    }

    func virtualPath(for url: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let full = url.standardizedFileURL.path
        guard full.hasPrefix(rootPath) else { return "/" + url.lastPathComponent }
        let rest = String(full.dropFirst(rootPath.count))
        return rest.isEmpty ? "/" : rest
    }

    func exists(_ path: String, cwd: String = "/") -> Bool {
        FileManager.default.fileExists(atPath: url(for: path, cwd: cwd).path)
    }

    func isDirectory(_ path: String, cwd: String = "/") -> Bool {
        var isDir: ObjCBool = false
        let found = FileManager.default.fileExists(atPath: url(for: path, cwd: cwd).path, isDirectory: &isDir)
        return found && isDir.boolValue
    }

    func list(_ path: String, cwd: String = "/") throws -> [ShellEntry] {
        let dirURL = url(for: path, cwd: cwd)
        guard isDirectory(path, cwd: cwd) else {
            throw ShellError.notDirectory(path)
        }
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey]
        let items = try FileManager.default.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: keys,
            options: []
        )
        return items.map { item in
            let values = try? item.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
            return ShellEntry(
                name: item.lastPathComponent,
                isDirectory: values?.isDirectory ?? false,
                size: Int64(values?.fileSize ?? 0)
            )
        }
        .sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    func read(_ path: String, cwd: String = "/") throws -> String {
        let target = url(for: path, cwd: cwd)
        guard FileManager.default.fileExists(atPath: target.path) else {
            throw ShellError.notFound(path)
        }
        guard !isDirectory(path, cwd: cwd) else {
            throw ShellError.isDirectory(path)
        }
        return try String(contentsOf: target, encoding: .utf8)
    }

    func write(_ path: String, content: String, cwd: String = "/", append: Bool = false) throws {
        let target = url(for: path, cwd: cwd)
        let dir = target.deletingLastPathComponent()
        if !FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        if append, FileManager.default.fileExists(atPath: target.path) {
            let handle = try FileHandle(forWritingTo: target)
            defer { try? handle.close() }
            try handle.seekToEnd()
            if let data = content.data(using: .utf8) { try handle.write(contentsOf: data) }
        } else {
            try content.write(to: target, atomically: true, encoding: .utf8)
        }
    }

    func mkdir(_ path: String, cwd: String = "/", recursive: Bool = false) throws {
        let target = url(for: path, cwd: cwd)
        if exists(path, cwd: cwd) {
            if isDirectory(path, cwd: cwd) && recursive { return }
            throw ShellError.alreadyExists(path)
        }
        if recursive {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        } else {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
        }
    }

    func remove(_ path: String, cwd: String = "/", recursive: Bool = false) throws {
        let virtual = Self.normalize(path, cwd: cwd)
        if virtual == "/" { throw ShellError.permissionDenied(path) }
        let target = url(for: path, cwd: cwd)
        guard FileManager.default.fileExists(atPath: target.path) else {
            throw ShellError.notFound(path)
        }
        if isDirectory(path, cwd: cwd) && !recursive {
            throw ShellError.isDirectory(path)
        }
        try FileManager.default.removeItem(at: target)
    }

    func copy(_ source: String, to destination: String, cwd: String = "/", recursive: Bool = false) throws {
        let srcURL = url(for: source, cwd: cwd)
        guard FileManager.default.fileExists(atPath: srcURL.path) else {
            throw ShellError.notFound(source)
        }
        var dstURL = url(for: destination, cwd: cwd)
        if isDirectory(source, cwd: cwd) && !recursive {
            throw ShellError.isDirectory(source)
        }
        if isDirectory(destination, cwd: cwd) {
            dstURL = dstURL.appendingPathComponent(srcURL.lastPathComponent)
        }
        try FileManager.default.copyItem(at: srcURL, to: dstURL)
    }

    func move(_ source: String, to destination: String, cwd: String = "/") throws {
        let srcURL = url(for: source, cwd: cwd)
        guard FileManager.default.fileExists(atPath: srcURL.path) else {
            throw ShellError.notFound(source)
        }
        var dstURL = url(for: destination, cwd: cwd)
        if isDirectory(destination, cwd: cwd) {
            dstURL = dstURL.appendingPathComponent(srcURL.lastPathComponent)
        }
        try FileManager.default.moveItem(at: srcURL, to: dstURL)
    }

    /// Свободное место на диске (в байтах), если доступно.
    func freeDiskSpace() -> Int64? {
        let values = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
}

/// Ошибки виртуальной файловой системы с Linux-подобными сообщениями.
enum ShellError: Error, LocalizedError {
    case notFound(String)
    case notDirectory(String)
    case isDirectory(String)
    case alreadyExists(String)
    case permissionDenied(String)
    case io(String)

    var errorDescription: String? {
        switch self {
        case .notFound(let path): return "\(path): No such file or directory"
        case .notDirectory(let path): return "\(path): Not a directory"
        case .isDirectory(let path): return "\(path): Is a directory"
        case .alreadyExists(let path): return "\(path): File exists"
        case .permissionDenied(let path): return "\(path): Permission denied"
        case .io(let message): return message
        }
    }
}
