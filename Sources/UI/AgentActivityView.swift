import SwiftUI
import Foundation

/// Активность агента под сообщением: что он делал, окно терминала и бенчмарк.
struct AgentActivityView: View {
    let events: [AgentEvent]
    let changes: [FileChange]
    let stats: GenerationStats?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(events) { event in
                if event.isTerminal {
                    TerminalEventCard(event: event)
                } else {
                    FileEventRow(event: event)
                }
            }
            if let stats, stats.duration > 0 || stats.completionTokens > 0 {
                BenchmarkBar(stats: stats)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Компактная строка файлового инструмента (создать/прочитать/удалить/анализ).
struct FileEventRow: View {
    let event: AgentEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: iconName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(event.status == .success ? Theme.indigo : Theme.rose)
                    .frame(width: 16)
                Text(event.title)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: event.status == .success ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .font(.system(size: 11))
                    .foregroundColor(event.status == .success ? Theme.mint : Theme.rose)
            }
            if !event.output.isEmpty && event.tool != .createFile && event.tool != .editFile && event.tool != .deleteFile {
                Text(event.output)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(8)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(.tertiarySystemGroupedBackground))
                    )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Theme.indigo.opacity(0.14), lineWidth: 1)
                )
        )
    }

    private var iconName: String {
        switch event.tool {
        case .createFile: return "doc.badge.plus"
        case .editFile: return "pencil"
        case .readFile: return "doc.text"
        case .deleteFile: return "trash"
        case .listFiles: return "folder"
        case .analyzeFile: return "magnifyingglass"
        case .runSandbox, .compileCode, .runTerminal: return "terminal"
        }
    }
}

/// Окно терминала в чате: команда/код и вывод среды выполнения.
struct TerminalEventCard: View {
    let event: AgentEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Circle().fill(Color(red: 0.98, green: 0.36, blue: 0.40)).frame(width: 7, height: 7)
                Circle().fill(Color(red: 0.99, green: 0.74, blue: 0.28)).frame(width: 7, height: 7)
                Circle().fill(Color(red: 0.22, green: 0.82, blue: 0.52)).frame(width: 7, height: 7)
                Text("Терминал · ocsh")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.55))
                    .padding(.leading, 4)
                Spacer()
                Text(event.tool.displayName)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundColor(.white.opacity(0.4))
                Image(systemName: event.status == .success ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .font(.system(size: 11))
                    .foregroundColor(event.status == .success ? Theme.mint : Theme.rose)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(Color.white.opacity(0.05))

            if !event.detail.isEmpty {
                Text(event.detail)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(Theme.cyan)
                    .lineLimit(10)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
            }
            if !event.output.isEmpty {
                Text(event.output)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(event.status == .success ? Color(white: 0.88) : Theme.rose)
                    .lineLimit(18)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.top, 5)
                    .padding(.bottom, 10)
            } else {
                Spacer().frame(height: 8)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(red: 0.06, green: 0.06, blue: 0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.cyan.opacity(0.20), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Бенчмарк ответа: время работы и скорость генерации в токенах в секунду.
struct BenchmarkBar: View {
    let stats: GenerationStats

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: "speedometer")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(Theme.indigo)
                Text("БЕНЧМАРК")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundColor(.secondary)
                    .tracking(0.5)
                Spacer(minLength: 2)
            }
            HStack(spacing: 12) {
                Label(String(format: "%.2f с", stats.duration), systemImage: "timer")
                Label(String(format: "%.1f ток/с", stats.tokensPerSecond), systemImage: "bolt.fill")
                    .foregroundColor(Theme.indigo)
            }
            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            Text(detailText)
                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(.tertiarySystemGroupedBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Theme.indigo.opacity(0.16), lineWidth: 1)
                )
        )
    }

    private var detailText: String {
        var parts = ["токенов: \(stats.completionTokens)"]
        if stats.promptTokens > 0 { parts.append("промпт: \(stats.promptTokens)") }
        return parts.joined(separator: " · ")
    }
}
