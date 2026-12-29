import SwiftUI

/// Карточка с информацией об устройстве и оценкой лимита jetsam.
struct DeviceCardView: View {
    let profile: DeviceProfile
    var onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                GradientIcon(systemName: "iphone.gen3", colors: [Theme.cyan, Theme.indigo], size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.deviceName)
                        .font(.system(.headline, design: .rounded).weight(.bold))
                        .foregroundColor(.white)
                    Text("\(profile.deviceIdentifier) · \(profile.cpuCount) ядер")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.75))
                }
                Spacer()
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .padding(8)
                        .background(Circle().fill(.white.opacity(0.18)))
                }
            }

            if let recommended = profile.recommendedModel {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundColor(Theme.amber)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Рекомендуемая модель")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(.white.opacity(0.7))
                        Text("\(recommended.name) · \(recommended.sizeText)")
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(.white.opacity(0.12))
                )
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                statTile(title: "Всего RAM", value: SizeFormat.text(profile.totalRAM), icon: "memorychip")
                statTile(title: "Лимит jetsam ≈", value: SizeFormat.text(profile.estimatedJetsamLimit), icon: "shield.lefthalf.filled")
                statTile(title: "Занято приложением", value: SizeFormat.text(profile.currentFootprint), icon: "app.badge")
                statTile(title: "Доступно под модель", value: SizeFormat.text(profile.memoryBudget), icon: "cube.box")
            }

            Text(profile.isUsingFallbackEstimate
                 ? "Точный остаток памяти недоступен — используется консервативная оценка по объёму RAM."
                 : "Лимит jetsam оценён как текущее потребление + os_proc_available_memory(). iOS может остановить приложение при превышении лимита.")
                .font(.caption2)
                .foregroundColor(.white.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.16, green: 0.12, blue: 0.38), Color(red: 0.36, green: 0.20, blue: 0.68), Color(red: 0.12, green: 0.45, blue: 0.65)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(.white.opacity(0.15), lineWidth: 1)
                )
                .shadow(color: Theme.violet.opacity(0.35), radius: 18, x: 0, y: 10)
        )
    }

    private func statTile(title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundColor(.white.opacity(0.7))
            Text(value)
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.white.opacity(0.10))
        )
    }
}

/// Карточка активной загрузки модели: прогресс, скорость, ETA, пауза/отмена.
struct DownloadCardView: View {
    let info: DownloadProgressInfo
    let onPause: () -> Void
    let onResume: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: info.isPaused ? "pause.circle.fill" : "arrow.down.circle.fill")
                    .font(.title3)
                    .foregroundColor(info.isPaused ? Theme.amber : Theme.indigo)
                VStack(alignment: .leading, spacing: 1) {
                    Text(info.fileName)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .lineLimit(1)
                    Text(statusText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                PillBadge(text: info.isPaused ? "Пауза" : "\(Int(info.progress * 100))%", color: info.isPaused ? Theme.amber : Theme.indigo)
            }

            if info.totalBytes > 0 {
                GradientProgressBar(progress: info.progress)
                HStack {
                    Text("\(SizeFormat.text(info.bytesDownloaded)) из \(SizeFormat.text(info.totalBytes))")
                    Spacer()
                    if !info.isPaused {
                        Text("\(SizeFormat.speed(info.bytesPerSecond)) · осталось \(SizeFormat.duration(info.etaSeconds ?? 0))")
                    }
                }
                .font(.caption2)
                .foregroundColor(.secondary)
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(Theme.indigo)
                Text("Получено \(SizeFormat.text(info.bytesDownloaded)) · сервер не сообщил размер")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 10) {
                if info.isPaused {
                    Button {
                        onResume()
                    } label: {
                        Label("Продолжить", systemImage: "play.fill")
                    }
                    .buttonStyle(GradientButtonStyle())
                } else {
                    Button {
                        onPause()
                    } label: {
                        Label("Пауза", systemImage: "pause.fill")
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .foregroundColor(Theme.indigo)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Theme.indigo.opacity(0.12))
                            )
                    }
                }
                Button(role: .destructive) {
                    onCancel()
                } label: {
                    Label("Отменить", systemImage: "xmark")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundColor(Theme.rose)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                Spacer()
            }
        }
        .card()
    }

    private var statusText: String {
        if info.isPaused { return "Загрузка приостановлена — можно продолжить с того же места" }
        return info.totalBytes > 0 ? "Скачивание модели…" : "Подключение к серверу…"
    }
}
