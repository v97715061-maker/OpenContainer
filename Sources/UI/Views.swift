import SwiftUI

/// Заглушка для пустых списков (аналог ContentUnavailableView, доступный на iOS 16+).
struct EmptyStateView: View {
    let title: String
    let systemImage: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Theme.accentGradient.opacity(0.14))
                    .frame(width: 96, height: 96)
                Image(systemName: systemImage)
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(Theme.accentGradient)
            }
            Text(title)
                .font(.system(.title3, design: .rounded).weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

/// Баннер с иконкой (ошибки, подсказки, статусы).
struct InfoBanner: View {
    let text: String
    var systemImage: String = "info.circle.fill"
    var color: Color = Theme.indigo

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundColor(color)
                .font(.system(size: 15, weight: .semibold))
            Text(text)
                .font(.footnote)
                .foregroundColor(.primary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(color.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(color.opacity(0.25), lineWidth: 1)
                )
        )
    }
}

/// Красивый переключатель с подписью (используется в настройках и моделях).
struct ChipButton: View {
    let title: String
    let systemImage: String
    var isSelected: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.caption.weight(.semibold))
                Text(title)
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundColor(isSelected ? .white : .primary.opacity(0.8))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(isSelected ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color(.tertiarySystemGroupedBackground)))
            )
        }
        .buttonStyle(.plain)
    }
}

/// Строка «ключ — значение» для карточек информации.
struct InfoRow: View {
    let title: String
    let value: String
    var valueColor: Color = .primary

    var body: some View {
        HStack {
            Text(title)
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundColor(valueColor)
                .multilineTextAlignment(.trailing)
        }
    }
}

/// Индикатор прогресса с градиентом.
struct GradientProgressBar: View {
    let progress: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.tertiarySystemFill))
                Capsule()
                    .fill(Theme.brandGradient)
                    .frame(width: max(6, geo.size.width * min(1, max(0, progress))))
                    .animation(.easeOut(duration: 0.2), value: progress)
            }
        }
        .frame(height: 8)
    }
}
