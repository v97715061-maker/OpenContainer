import SwiftUI

/// Раздел «Проверка»: быстрый самотест сборки на устройстве.
struct SelfCheckView: View {
    @StateObject private var model = SelfCheckModel()

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    headerCard
                    runButton
                    if model.finished {
                        summaryCard
                    }
                    stepsCard
                    noteCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("Проверка")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                GradientIcon(systemName: "checkmark.seal.fill", colors: [Theme.mint, Theme.cyan], size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Быстрая проверка сборки")
                        .font(.system(.headline, design: .rounded).weight(.bold))
                    Text("Самотест готовности приложения")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Text("Приложение само отдаёт команды агенту: создаёт файл с кодом, читает и анализирует его, изменяет, запускает в песочнице, проверяет через терминал и удаляет. Так видно, что все основные функции работают.")
                .font(.footnote)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
    }

    private var runButton: some View {
        Button {
            model.run()
        } label: {
            HStack(spacing: 8) {
                if model.isRunning {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                    Text("Проверка выполняется…")
                } else {
                    Image(systemName: "play.fill")
                    Text(model.finished ? "Запустить проверку ещё раз" : "Запустить проверку")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(GradientButtonStyle(colors: [Theme.mint, Theme.indigo], isEnabled: !model.isRunning))
        .disabled(model.isRunning)
    }

    private var summaryCard: some View {
        let failed = model.steps.contains { $0.state == .failed }
        return HStack(spacing: 10) {
            Image(systemName: failed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(failed ? Theme.rose : Theme.mint)
            Text(model.summary)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundColor(.primary)
            Spacer()
        }
        .card(padding: 14)
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Шаги проверки", systemImage: "list.bullet.clipboard.fill", tint: Theme.indigo)
            ForEach(model.steps) { step in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: step.icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(step.state == .failed ? Theme.rose : (step.state == .passed ? Theme.mint : Theme.indigo))
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(step.title)
                            .font(.system(.footnote, design: .rounded).weight(.semibold))
                        if !step.detail.isEmpty {
                            Text(step.detail)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 4)
                    stateView(step.state)
                }
                if step.id != model.steps.last?.id {
                    Divider()
                }
            }
        }
        .card()
    }

    @ViewBuilder
    private func stateView(_ state: SelfCheckStep.State) -> some View {
        switch state {
        case .pending:
            Image(systemName: "circle")
                .font(.system(size: 14))
                .foregroundColor(.secondary.opacity(0.5))
        case .running:
            ProgressView()
                .controlSize(.mini)
                .tint(Theme.indigo)
        case .passed:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15))
                .foregroundColor(Theme.mint)
        case .failed:
            Image(systemName: "xmark.octagon.fill")
                .font(.system(size: 15))
                .foregroundColor(Theme.rose)
        }
    }

    private var noteCard: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle.fill")
                .foregroundColor(Theme.cyan)
            Text("Проверка работает без нейросети и не требует загруженной модели. Тестовые файлы создаются в папке «_selfcheck» текущей рабочей области и удаляются после проверки.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 14)
    }
}

#Preview {
    NavigationStack {
        SelfCheckView()
    }
}
