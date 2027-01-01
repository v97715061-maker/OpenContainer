import SwiftUI

/// Экран «Фон и память»: удержание приложения в фоне и лимит Jetsam (TrollStore).
struct BackgroundSettingsView: View {
    @ObservedObject private var keeper = BackgroundKeeper.shared
    @State private var enabled = BackgroundKeeper.shared.isEnabled

    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    statusCard
                    memoryCard
                    noteCard
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("Фон и память")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            enabled = BackgroundKeeper.shared.isEnabled
            keeper.applyMaximumMemoryLimit()
        }
        .onReceive(timer) { _ in
            keeper.refreshMemory()
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(title: "Работа в фоне", systemImage: "moon.zzz.fill", tint: Theme.violet)
                Spacer()
                PillBadge(
                    text: keeper.isRunning ? "активна" : "выключена",
                    color: keeper.isRunning ? Theme.mint : .secondary
                )
            }
            Toggle(isOn: Binding(
                get: { enabled },
                set: { value in
                    enabled = value
                    keeper.setEnabled(value)
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Оставаться в фоне")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    Text("Не даёт iOS усыпить приложение: агент и загрузки продолжают работать при свёрнутом окне")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .tint(Theme.violet)
            .disabled(!BackgroundKeeper.isTrollStoreBuild)

            InfoRow(title: "Статус", value: keeper.statusText)
            if !BackgroundKeeper.isTrollStoreBuild {
                InfoBanner(
                    text: "Фоновая работа и максимальный лимит памяти включены только в сборке для TrollStore (OpenContainer.tipa). Установите .tipa через TrollStore.",
                    systemImage: "exclamationmark.triangle.fill",
                    color: Theme.amber
                )
            }
        }
        .card()
    }

    private var memoryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Лимит памяти (Jetsam)", systemImage: "memorychip.fill", tint: Theme.cyan)
            InfoRow(title: "Лимит Jetsam", value: "\(keeper.memoryLimitMB) МБ", valueColor: Theme.mint)
            InfoRow(title: "Цель (максимум)", value: "\(keeper.memoryLimitTargetMB) МБ")
            InfoRow(title: "Статус лимита", value: keeper.memoryLimitStatus)
            InfoRow(title: "Занято приложением", value: "\(keeper.footprintMB) МБ")
            InfoRow(title: "Запас до Jetsam", value: "\(keeper.availableMemoryMB) МБ")
            InfoRow(title: "Всего RAM", value: "\(keeper.physicalMemoryMB) МБ")
            ProgressView(
                value: Double(max(keeper.footprintMB, 0)),
                total: Double(max(keeper.footprintMB + keeper.availableMemoryMB, 1))
            )
            .tint(Theme.cyan)
            Button {
                keeper.applyMaximumMemoryLimit()
            } label: {
                Label("Применить максимум и обновить", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(GradientButtonStyle(colors: [Theme.cyan, Theme.indigo]))
            .disabled(!BackgroundKeeper.isTrollStoreBuild)
        }
        .card()
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Как это работает")
                .font(.system(.footnote, design: .rounded).weight(.semibold))
            Text("""
            • Лимит памяти поднимается напрямую через ядро: приложение с entitlement com.apple.private.memorystatus вызывает memorystatus_control(SET_JETSAM_TASK_LIMIT) и ставит лимит «вся RAM минус 128 МБ» (на этом устройстве это максимум, близкий к пределу без kernel panic). Множитель Jetsam в Dopamine к TrollStore-приложению не применяется: launchd запускает его с лимитом «unlimited», поэтому лимит выставляется из самого приложения.
            • Дополнительно в .tipa вшиты com.apple.developer.kernel.increased-memory-limit и com.apple.developer.kernel.increased-debugging-memory-limit — они поднимают штатный лимит ядра, если вызов memorystatus_control недоступен.
            • Полностью отключить Jetsam без уязвимости ядра нельзя: при превышении выставленного лимита система убьёт приложение. Слишком высокий лимит при заполнении RAM может привести к зависанию или перезагрузке (kernel panic) — это ожидаемый риск.
            • Фон удерживается тихим аудиоканалом (режим audio в UIBackgroundModes) + background task. Это расходует батарею; при необходимости выключайте тумблер.
            • Если лимит не применяется (в статусе ошибка) — пришлите номер ошибки и версию iOS с этого экрана.
            """)
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 14)
    }
}

#Preview {
    NavigationStack {
        BackgroundSettingsView()
    }
}
