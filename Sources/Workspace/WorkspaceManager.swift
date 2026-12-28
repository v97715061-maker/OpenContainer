import Foundation

/// Менеджер рабочей области пользователя (файлы в Documents).
enum WorkspaceManager {
    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static func listFiles() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: documentsDirectory, includingPropertiesForKeys: nil)
    }

    static func readFile(at url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    static func writeFile(named fileName: String, content: String) throws {
        let url = documentsDirectory.appendingPathComponent(fileName)
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    static func deleteFile(at url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }
}
