import Foundation

/// Результат выполнения команды в Linux-окружении.
struct ShellOutput {
    let text: String
    let exitCode: Int32
    let shouldClear: Bool

    static func ok(_ text: String = "") -> ShellOutput {
        ShellOutput(text: text, exitCode: 0, shouldClear: false)
    }

    static func error(_ text: String) -> ShellOutput {
        ShellOutput(text: text, exitCode: 1, shouldClear: false)
    }
}

/// Встроенный Linux-подобный shell (песочница без `Process`/`system`/`popen`).
/// Поддерживает пайпы `|`, перенаправления `>` / `>>`, цепочки `&&` / `;`.
final class LinuxShell {
    let fs = ShellFS()
    let user = "user"
    let host = "opencontainer"
    var cwd = "/"
    private(set) var history: [String] = []
    private let sandbox = SandboxEngine()

    var env: [String: String] {
        [
            "USER": user,
            "HOME": "/",
            "PWD": cwd,
            "SHELL": "/bin/ocsh",
            "PATH": "/usr/local/bin:/usr/bin:/bin",
            "TERM": "xterm-256color",
            "LANG": "ru_RU.UTF-8",
            "HOSTNAME": host,
            "OS": "OpenContainer Linux 0.1.7"
        ]
    }

    var prompt: String { "\(user)@\(host):\(cwd)$" }

    /// Выполняет строку команд.
    func run(_ line: String) -> ShellOutput {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .ok() }
        history.append(trimmed)

        var lastOutput = ShellOutput.ok()
        for chainPart in Self.splitOutsideQuotes(trimmed, separators: ["&&", ";"]) {
            let command = chainPart.trimmingCharacters(in: .whitespaces)
            if command.isEmpty { continue }
            lastOutput = runPipeline(command, original: trimmed)
            if lastOutput.exitCode != 0 { break }
            if lastOutput.shouldClear { return lastOutput }
        }
        return lastOutput
    }

    private func runPipeline(_ command: String, original: String) -> ShellOutput {
        let stages = Self.splitOutsideQuotes(command, separators: ["|"])
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !stages.isEmpty else { return .ok() }

        var stdin = ""
        var exitCode: Int32 = 0
        for (index, stage) in stages.enumerated() {
            var tokens = Self.tokenize(stage)
            guard !tokens.isEmpty else { continue }

            // Перенаправления вывода: > file / >> file
            var redirect: (path: String, append: Bool)?
            if let gtIndex = tokens.firstIndex(where: { $0 == ">" || $0 == ">>" }) {
                let append = tokens[gtIndex] == ">>"
                if gtIndex + 1 < tokens.count {
                    redirect = (tokens[gtIndex + 1], append)
                }
                tokens = Array(tokens[..<gtIndex])
            }

            let commandName = tokens[0]
            let args = Array(tokens.dropFirst())
            let isLast = index == stages.count - 1
            let result = execute(commandName, args: args, stdin: stdin, isLast: isLast)
            exitCode = result.exitCode

            if let redirect {
                if result.exitCode == 0 {
                    let text = result.text + (result.text.isEmpty ? "" : "\n")
                    do {
                        try fs.write(redirect.path, content: text, cwd: cwd, append: redirect.append)
                    } catch {
                        return .error("ocsh: \(redirect.path): \(error.localizedDescription)")
                    }
                }
                stdin = ""
                if isLast { return ShellOutput(text: "", exitCode: exitCode, shouldClear: false) }
            } else {
                stdin = result.text
            }
        }
        _ = original
        return ShellOutput(text: stdin, exitCode: exitCode, shouldClear: false)
    }

    /// Регистрирует в истории команду и возвращает результат.
    func execute(_ command: String, args: [String], stdin: String, isLast: Bool) -> ShellOutput {
        if !isLast && ["cd", "clear", "help", "history", "fetch", "neofetch"].contains(command) {
            return .error("ocsh: \(command): не участвует в пайпе")
        }
        return runCommand(command, args: args, stdin: stdin)
    }

    var sandboxEngine: SandboxEngine { sandbox }

    // MARK: - Парсер

    static func splitOutsideQuotes(_ text: String, separators: [String]) -> [String] {
        var result: [String] = []
        var current = ""
        var quote: Character?
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if let activeQuote = quote {
                current.append(ch)
                if ch == activeQuote { quote = nil }
                i += 1
                continue
            }
            if ch == "\"" || ch == "'" {
                quote = ch
                current.append(ch)
                i += 1
                continue
            }
            var matched: String?
            for sep in separators where i + sep.count <= chars.count {
                let piece = String(chars[i..<(i + sep.count)])
                if piece == sep { matched = sep; break }
            }
            if let matched {
                result.append(current)
                current = ""
                i += matched.count
            } else {
                current.append(ch)
                i += 1
            }
        }
        result.append(current)
        return result
    }

    static func tokenize(_ text: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var quote: Character?
        var hasContent = false
        var escaping = false

        for ch in text {
            if escaping {
                current.append(ch)
                escaping = false
                hasContent = true
                continue
            }
            if ch == "\\" && quote != "'" {
                escaping = true
                continue
            }
            if let activeQuote = quote {
                if ch == activeQuote {
                    quote = nil
                } else {
                    current.append(ch)
                }
                hasContent = true
                continue
            }
            if ch == "\"" || ch == "'" {
                quote = ch
                hasContent = true
                continue
            }
            if ch == " " || ch == "\t" {
                if hasContent {
                    tokens.append(current)
                    current = ""
                    hasContent = false
                }
                continue
            }
            current.append(ch)
            hasContent = true
        }
        if hasContent { tokens.append(current) }
        return tokens
    }
}
