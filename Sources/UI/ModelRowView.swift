import SwiftUI

/// Строка модели в каталоге: описание, вердикт совместимости и действия.
struct ModelRowView: View {
    let model: CatalogModel
    let verdict: ModelVerdict
    let isInstalled: Bool
    let isActive: Bool
    let activeDownload: DownloadProgressInfo?
    let onDownload: () -> Void
    let onSelect: () -> Void
    let onDelete: () -> Void

    private var isDownloadingThis: Bool {
        activeDownload?.modelID == model.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                GradientIcon(
                    systemName: model.coding ? "chevron.left.forwardslash.chevron.right" : "brain",
                    colors: model.coding ? [Theme.violet, Theme.rose] : [Theme.indigo, Theme.cyan],
                    size: 38
                )
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(model.name)
                            .font(.system(.subheadline, design: .rounded).weight(.bold))
                            .lineLimit(1)
                        if model.coding {
                            PillBadge(text: "код", color: Theme.rose)
                        }
                    }
                    Text("\(model.family) · \(model.params) · Q4_K_M · \(model.sizeText)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                verdictBadge
            }

            Text(model.summary)
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                if isInstalled {
                    if isActive {
                        Label("Активная модель", systemImage: "checkmark.circle.fill")
                            .font(.system(.caption, design: .rounded).weight(.semibold))
                            .foregroundColor(Theme.mint)
                    } else {
                        Button {
                            onSelect()
                        } label: {
                            Label("Использовать", systemImage: "checkmark.circle")
                        }
                        .buttonStyle(GradientButtonStyle(colors: [Theme.mint, Theme.cyan]))
                    }
                    Spacer()
                    Button(role: .destructive) {
                        onDelete()
                    } label: {
                        Image(systemName: "trash")
                            .font(.subheadline)
                            .foregroundColor(Theme.rose)
                            .padding(8)
                            .background(Circle().fill(Theme.rose.opacity(0.12)))
                    }
                    .accessibilityLabel("Удалить модель")
                } else if isDownloadingThis {
                    Text("Загрузка идёт — управление в карточке выше")
                        .font(.caption2)
                        .foregroundColor(Theme.indigo)
                    Spacer()
                } else {
                    Button(action: onDownload) {
                        Label(downloadTitle, systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(GradientButtonStyle(isEnabled: canDownload))
                    .disabled(!canDownload)
                    Spacer()
                }
            }
        }
        .card(padding: 14)
    }

    private var canDownload: Bool {
        if verdict == .tooBig { return false }
        if activeDownload != nil && !isDownloadingThis { return false }
        return true
    }

    private var downloadTitle: String {
        if verdict == .tooBig { return "Не хватит памяти" }
        if activeDownload != nil && !isDownloadingThis { return "Идёт другая загрузка" }
        return "Скачать · \(model.sizeText)"
    }

    @ViewBuilder
    private var verdictBadge: some View {
        switch verdict {
        case .recommended:
            PillBadge(text: "Рекомендуем", color: Theme.mint)
        case .fits:
            PillBadge(text: "Поместится", color: Theme.cyan)
        case .risky:
            PillBadge(text: "Рискованно", color: Theme.amber)
        case .tooBig:
            PillBadge(text: "Мало памяти", color: Theme.rose)
        }
    }
}
