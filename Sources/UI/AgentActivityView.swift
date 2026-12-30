import SwiftUI
import Foundation

/// Активность агента под сообщением: консоль с текущим действием и полной
/// историей записей, затем бенчмарк.
struct AgentActivityView: View {
    let events: [AgentEvent]
    let changes: [FileChange]
    let stats: GenerationStats?
    var status: String = ""
    var log: [AgentLogEntry] = []
    var isRunning: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !isRunning || !log.isEmpty || !status.isEmpty || !events.isEmpty {
                AgentConsoleView(
                    status: effectiveStatus,
                    log: effectiveLog,
                    isRunning: isRunning
                )
            }
            if let stats, stats.duration > 0 || stats.completionTokens > 0 {
                BenchmarkBar(stats: stats)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var effectiveStatus: String {
        if !status.isEmpty { return status }
        if let last = events.last {
            return last.title
        }
        return isRunning ? "Агент работает…" : "Готово"
    }

    /// Если история ещё не передана родителем, строим её из событий.
    private var effectiveLog: [AgentLogEntry] {
        if !log.isEmpty { return log }
        var entries: [AgentLogEntry] = []
        for event in events {
            if event.isTerminal {
                entries.append(AgentLogEntry(kind: .command, text: event.title, date: event.date))
                if !event.detail.isEmpty {
                    entries.append(AgentLogEntry(kind: .command, text: event.detail, date: event.date))
                }
                if !event.output.isEmpty {
                    entries.append(AgentLogEntry(kind: .info, text: event.output, date: event.date))
                }
            } else {
                let kind: AgentLogEntry.Kind = event.status == .failure ? .failure : .command
                entries.append(AgentLogEntry(kind: kind, text: event.title, date: event.date))
                if !event.output.isEmpty {
                    entries.append(AgentLogEntry(kind: .info, text: event.output, date: event.date))
                }
            }
        }
        return entries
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
