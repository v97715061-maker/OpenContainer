import Foundation

/// Структурный анализ текстового файла для инструмента `analyze_file`.
enum FileAnalyzer {
    static func analyze(filename: String, content: String) -> String {
        let lines = content.components(separatedBy: .newlines)
        let nonEmptyLines = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        let maxLineLength = lines.map { $0.count }.max() ?? 0
        let longestLine = lines.max(by: { $0.count < $1.count }) ?? ""

        var issues: [String] = []
        if content.isEmpty { issues.append("Файл пустой.") }
        if nonEmptyLines.count > 500 {
            issues.append("Файл большой (\(nonEmptyLines.count) строк) — рекомендуется разбить на модули.")
        }
        if maxLineLength > 120 {
            issues.append("Слишком длинная строка (\(maxLineLength) символов): «\(longestLine.prefix(80))…»")
        }
        for (index, line) in lines.enumerated() where line.contains("TODO") || line.contains("FIXME") || line.contains("XXX") {
            let marker = line.contains("TODO") ? "TODO" : (line.contains("FIXME") ? "FIXME" : "XXX")
            issues.append("Строка \(index + 1): найден маркер \(marker)")
        }

        var report = "Анализ файла \(filename):\n"
        report += "- Строк всего: \(lines.count)\n"
        report += "- Непустых строк: \(nonEmptyLines.count)\n"
        report += "- Максимальная длина строки: \(maxLineLength)\n"
        if issues.isEmpty {
            report += "- Проблем не выявлено."
        } else {
            report += "- Выявленные проблемы:\n" + issues.map { "  • \($0)" }.joined(separator: "\n")
        }
        return report
    }
}
