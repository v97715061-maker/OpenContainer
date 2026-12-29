import SwiftUI

/// Сегмент сообщения: обычный текст или блок кода.
enum MessageSegment: Identifiable {
    case text(String)
    case code(language: String, code: String)

    var id: String {
        switch self {
        case .text(let value): return "t:" + String(value.prefix(40)) + "\(value.count)"
        case .code(_, let code): return "c:" + String(code.prefix(40)) + "\(code.count)"
        }
    }

    /// Разбивает markdown-текст на текстовые и кодовые блоки (``` ... ```).
    static func parse(_ raw: String) -> [MessageSegment] {
        var segments: [MessageSegment] = []
        var remaining = raw
        while let start = remaining.range(of: "```") {
            let before = String(remaining[..<start.lowerBound])
            if !before.isEmpty { segments.append(.text(before)) }
            let afterStart = remaining[start.upperBound...]
            guard let end = afterStart.range(of: "```") else {
                // Незакрытый блок кода (например, во время стриминга).
                let body = String(afterStart)
                let parts = body.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
                let language = parts.first.map(String.init) ?? ""
                let code = parts.count > 1 ? String(parts[1]) : body
                segments.append(.code(language: language.trimmingCharacters(in: .whitespaces), code: code))
                return segments
            }
            let block = String(afterStart[..<end.lowerBound])
            let parts = block.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            let language = parts.first.map(String.init) ?? ""
            let code = parts.count > 1 ? String(parts[1]) : block
            segments.append(.code(language: language.trimmingCharacters(in: .whitespaces), code: code))
            remaining = String(afterStart[end.upperBound...])
        }
        if !remaining.isEmpty { segments.append(.text(remaining)) }
        return segments
    }
}

/// Отображение текста сообщения с поддержкой markdown и блоков кода.
struct MarkdownMessageView: View {
    let text: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let segments = MessageSegment.parse(text)
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(segments.indices, id: \.self) { index in
                let segment = segments[index]
                switch segment {
                case .text(let value):
                    if let attributed = try? AttributedString(
                        markdown: value,
                        options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
                    ) {
                        Text(attributed)
                            .font(.system(size: 15))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(value)
                            .font(.system(size: 15))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                case .code(let language, let code):
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                                .font(.system(size: 9, weight: .bold))
                            Text(language.isEmpty ? "code" : language)
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            Spacer()
                        }
                        .foregroundColor(Theme.cyan.opacity(0.9))
                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(code.trimmingCharacters(in: .newlines))
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundColor(Color(white: 0.92))
                                .textSelection(.enabled)
                        }
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(red: 0.07, green: 0.06, blue: 0.13))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(Theme.cyan.opacity(0.18), lineWidth: 1)
                            )
                    )
                }
            }
        }
    }
}
