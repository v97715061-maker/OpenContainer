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
            keeper.refreshMemory()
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
            InfoRow(title: "Занято приложением", value: "\(keeper.footprintMB) МБ")
            InfoRow(title: "Запас до Jetsam", value: "\(keeper.availableMemoryMB) МБ")
            InfoRow(title: "Всего RAM", value: "\(keeper.physicalMemoryMB) МБ")
            ProgressView(
                value: Double(max(keeper.footprintMB, 0)),
                total: Double(max(keeper.footprintMB + keeper.availableMemoryMB, 1))
            )
            .tint(Theme.cyan)
            Button {
                keeper.refreshMemory()
            } label: {
                Label("Обновить данные", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(GradientButtonStyle(colors: [Theme.cyan, Theme.indigo]))
        }
        .card()
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Как это работает")
                .font(.system(.footnote, design: .rounded).weight(.semibold))
            Text("""
            • В .tipa вшиты entitlements com.apple.developer.kernel.increased-memory-limit и com.apple.developer.kernel.increased-debugging-memory-limit — ядро выдаёт приложению максимальный лимит Jetsam, который поддерживает ваша модель iPhone (выше обычного лимита приложений).
            • Полностью отключить Jetsam или поднять лимит выше значения из device tree нельзя без уязвимости ядра: при исчерпании RAM система сначала убьёт приложение, а не телефон. Поэтому «до kernel panic» — это и есть потолок, разрешённый ядром.
            • Фон удерживается тихим аудиоканалом (режим audio в UIBackgroundModes) + background task. Это расходует батарею; при необходимости выключайте тумблер.
            • Если фон не включается или приложение вылетает — пришлите версию iOS и текст ошибки/статус с этого экрана.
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
