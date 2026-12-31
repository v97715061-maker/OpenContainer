import Foundation

/// Языки и типы файлов, которые умеет проверять/запускать встроенная среда.
enum CodeLanguage: String, CaseIterable {
    case javascript, python, shell
    case typescript, html, css, json, swift, c, cpp, java, kotlin, go, rust

    var displayName: String {
        switch self {
        case .javascript: return "JavaScript"
        case .python: return "Python"
        case .shell: return "Shell"
        case .typescript: return "TypeScript"
        case .html: return "HTML"
        case .css: return "CSS"
        case .json: return "JSON"
        case .swift: return "Swift"
        case .c: return "C"
        case .cpp: return "C++"
        case .java: return "Java"
        case .kotlin: return "Kotlin"
        case .go: return "Go"
        case .rust: return "Rust"
        }
    }

    /// Настоящие движки выполнения: JS (JavaScriptCore), Python (транслятор), Shell (ocsh).
    var isExecutable: Bool {
        self == .javascript || self == .python || self == .shell
    }

    static func detect(filename: String) -> CodeLanguage? {
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "js", "mjs", "cjs", "jsx": return .javascript
        case "py", "pyw": return .python
        case "sh", "bash", "zsh": return .shell
        case "ts", "tsx": return .typescript
        case "html", "htm": return .html
        case "css": return .css
        case "json", "jsonc": return .json
        case "swift": return .swift
        case "c", "h": return .c
        case "cpp", "cc", "cxx", "hpp", "hh": return .cpp
        case "java": return .java
        case "kt", "kts": return .kotlin
        case "go": return .go
        case "rs": return .rust
        default: return nil
        }
    }

    static func detect(code: String) -> CodeLanguage {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("#!") {
            let first = trimmed.components(separatedBy: .newlines).first?.lowercased() ?? ""
            if first.contains("python") { return .python }
            if first.contains("bash") || first.contains("sh") || first.contains("zsh") { return .shell }
            if first.contains("node") { return .javascript }
        }
        let pythonMarkers = ["def ", "import ", "from ", "elif ", "range(", "print("]
        let hasPython = pythonMarkers.contains { trimmed.contains($0) }
        let hasBrace = trimmed.contains("{") || trimmed.contains(";")
        if hasPython && !hasBrace { return .python }
        if trimmed.hasPrefix("<") && trimmed.contains("</") { return .html }
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            if (try? JSONSerialization.jsonObject(with: Data(trimmed.utf8))) != nil { return .json }
        }
        return .javascript
    }

    static func detect(explicit: String?, filename: String?, code: String) -> CodeLanguage {
        if let explicit = explicit?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines), !explicit.isEmpty {
            switch explicit {
            case "js", "javascript", "node": return .javascript
            case "py", "python", "python3": return .python
            case "sh", "bash", "shell": return .shell
            case "ts", "typescript": return .typescript
            case "html": return .html
            case "css": return .css
            case "json": return .json
            case "swift": return .swift
            case "c": return .c
            case "cpp", "c++": return .cpp
            case "java": return .java
            case "kotlin", "kt": return .kotlin
            case "go", "golang": return .go
            case "rust", "rs": return .rust
            default: break
            }
        }
        if let filename, let detected = detect(filename: filename) { return detected }
        return detect(code: code)
    }
}

/// Единая точка запуска/проверки кода для UI, агента и самопроверки.
enum CodeExecutor {
    static func run(code: String, language: CodeLanguage) -> ExecutionResult {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return ExecutionResult(exitCode: 1, stdout: "", stderr: "Ошибка: пустой код")
        }
        if language == .shell {
            let shell = LinuxShell()
            let output = shell.run(code)
            let ok = output.exitCode == 0
            return ExecutionResult(
                exitCode: Int(output.exitCode),
                stdout: ok ? output.text : "",
                stderr: ok ? "" : output.text
            )
        }
        return SandboxEngine().run(code: code, language: language)
    }

    static func runFile(at url: URL) -> ExecutionResult {
        let language = CodeLanguage.detect(filename: url.lastPathComponent) ?? .javascript
        do {
            let code = try String(contentsOf: url, encoding: .utf8)
            return run(code: code, language: language)
        } catch {
            return ExecutionResult(
                exitCode: 1,
                stdout: "",
                stderr: "Не удалось прочитать файл: \(error.localizedDescription)"
            )
        }
    }
}
