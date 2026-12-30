import SwiftUI

/// Окно консоли агента в чате: что выполняется сейчас и полная история записей.
struct AgentConsoleView: View {
    let status: String
    let log: [AgentLogEntry]
    let isRunning: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            currentStatus
            Divider().overlay(Color.white.opacity(0.08))
            logView
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(red: 0.055, green: 0.06, blue: 0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.cyan.opacity(0.22), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var header: some View {
        HStack(spacing: 5) {
            Circle().fill(Color(red: 0.98, green: 0.36, blue: 0.40)).frame(width: 7, height: 7)
            Circle().fill(Color(red: 0.99, green: 0.74, blue: 0.28)).frame(width: 7, height: 7)
            Circle().fill(Color(red: 0.22, green: 0.82, blue: 0.52)).frame(width: 7, height: 7)
            Text("АГЕНТ · КОНСОЛЬ")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.65))
                .tracking(0.6)
                .padding(.leading, 4)
            Spacer()
            Text("\(log.count) записей")
                .font(.system(size: 9, design: .monospaced))
                .foregroundColor(.white.opacity(0.35))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.05))
    }

    private var currentStatus: some View {
        HStack(alignment: .top, spacing: 7) {
            if isRunning {
                ProgressView()
                    .controlSize(.mini)
                    .tint(Theme.cyan)
                    .scaleEffect(0.8)
                    .frame(width: 12, height: 12)
            } else {
                Circle()
                    .fill(isFailed ? Theme.rose : Theme.mint)
                    .frame(width: 7, height: 7)
                    .padding(.top, 3)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(isRunning ? "СЕЙЧАС" : "СТАТУС")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.4))
                Text(currentText)
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundColor(isRunning ? Theme.cyan : (isFailed ? Theme.rose : Theme.mint))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var currentText: String {
        let trimmed = status.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return isRunning ? "Агент работает…" : "Готово"
    }

    private var isFailed: Bool {
        let lower = status.lowercased()
        return lower.contains("ошиб") || lower.contains("error")
    }

    private var logView: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if log.isEmpty {
                        Text(isRunning ? "Ожидание первых событий…" : "Нет записей.")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundColor(.white.opacity(0.35))
                            .padding(.vertical, 4)
                    } else {
                        ForEach(log) { entry in
                            logRow(entry).id(entry.id)
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: log.isEmpty ? 40 : 220)
            .onChange(of: log.count) { _ in
                withAnimation(.easeOut(duration: 0.15)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
    }

    private func logRow(_ entry: AgentLogEntry) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text(Self.timeFormatter.string(from: entry.date))
                .font(.system(size: 9, design: .monospaced))
                .foregroundColor(.white.opacity(0.3))
                .frame(width: 50, alignment: .leading)
            Text(entry.text)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundColor(color(for: entry.kind))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func color(for kind: AgentLogEntry.Kind) -> Color {
        switch kind {
        case .info: return Color(white: 0.78)
        case .command: return Theme.cyan
        case .success: return Theme.mint
        case .failure: return Theme.rose
        }
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
}
