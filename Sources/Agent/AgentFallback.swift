import Foundation

/// Страховка на случай, когда маленькая локальная модель отвечает кодом
/// в markdown вместо JSON-вызова `create_file`. Агент всё равно создаёт файл.
enum AgentFallback {
    static func toolCall(
        forUserRequest request: String,
        assistantResponse response: String,
        alreadyActed: Bool
    ) -> ToolCall? {
        guard !alreadyActed else { return nil }
        let lowerRequest = request.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard looksLikeCreationRequest(lowerRequest) else { return nil }

        let block = extractCodeBlock(from: response)
        let requestedName = firstFilename(in: request)
        let prose = response.components(separatedBy: "```").first ?? response
        let mentionedName = firstFilename(in: prose)
        let mentionsFile = lowerRequest.contains("файл") || lowerRequest.contains("file")
        guard block != nil || mentionsFile || requestedName != nil || mentionedName != nil else {
            return nil
        }

        let filename = requestedName ?? mentionedName ?? suggestedFilename(language: block?.language, code: block?.code ?? response)
        let rawContent = block?.code ?? cleanPlainContent(response)
        let content = rawContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return nil }
        return ToolCall(tool: .createFile, arguments: [
            "filename": filename,
            "content": content + "\n"
        ])
    }

    // MARK: - Намерение

    private static func looksLikeCreationRequest(_ text: String) -> Bool {
        let questionPrefixes = ["как ", "что ", "почему ", "зачем ", "объясни", "расскажи", "how ", "what ", "why "]
        if questionPrefixes.contains(where: { text.hasPrefix($0) }) { return false }
        let verbs = [
            "создай", "создать", "сделай", "сделать", "напиши", "написать",
            "сохрани", "сохранить", "запиши", "записать", "сгенерируй", "сгенерировать",
            "create", "make", "write", "save", "generate", "build"
        ]
        return verbs.contains { text.contains($0) }
    }

    // MARK: - Код и имя файла

    private static func extractCodeBlock(from text: String) -> (language: String?, code: String)? {
        guard let open = text.range(of: "```") else { return nil }
        let afterOpen = text[open.upperBound...]
        let lineEnd = afterOpen.firstIndex(of: "\n") ?? afterOpen.endIndex
        let language = String(afterOpen[..<lineEnd]).trimmingCharacters(in: .whitespaces)
        let bodyStart = lineEnd < afterOpen.endIndex ? afterOpen.index(after: lineEnd) : afterOpen.endIndex
        let rest = afterOpen[bodyStart...]
        let close = rest.range(of: "```")
        let body = close.map { String(rest[..<$0.lowerBound]) } ?? String(rest)
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return (language.isEmpty ? nil : language.lowercased(), body)
    }

    private static func firstFilename(in text: String) -> String? {
        let pattern = #"[A-Za-z0-9_\-/]+\.(?:txt|md|js|mjs|html|htm|css|json|py|swift|c|cpp|h|java|ts|tsx|jsx|sh|xml|yml|yaml|csv|svg)"#
        guard let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let name = String(text[range])
        guard !name.hasPrefix("http"), !name.contains("..") else { return nil }
        return name
    }

    private static func suggestedFilename(language: String?, code: String) -> String {
        let lang = (language ?? "").lowercased()
        if lang.contains("html") { return "index.html" }
        if lang.contains("css") { return "styles.css" }
        if lang.contains("python") || lang == "py" { return "main.py" }
        if lang.contains("swift") { return "main.swift" }
        if lang.contains("javascript") || lang == "js" || lang == "ts" || lang == "typescript" {
            return "main.js"
        }
        if lang.contains("json") { return "data.json" }
        let lower = code.lowercased()
        if lower.contains("<html") { return "index.html" }
        if lower.contains("console.log") || lower.contains("function ") || lower.contains("=>") {
            return "main.js"
        }
        if lower.contains("def ") && lower.contains(":") { return "main.py" }
        return "output.txt"
    }

    private static func cleanPlainContent(_ response: String) -> String {
        response.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
