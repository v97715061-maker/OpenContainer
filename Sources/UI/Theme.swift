import SwiftUI

/// Единая палитра и градиенты приложения.
enum Theme {
    static let indigo = Color(red: 0.38, green: 0.36, blue: 0.96)
    static let violet = Color(red: 0.62, green: 0.34, blue: 0.98)
    static let cyan = Color(red: 0.22, green: 0.78, blue: 0.96)
    static let mint = Color(red: 0.20, green: 0.84, blue: 0.66)
    static let amber = Color(red: 0.99, green: 0.72, blue: 0.28)
    static let rose = Color(red: 0.98, green: 0.36, blue: 0.52)

    static let brandGradient = LinearGradient(
        colors: [indigo, violet, cyan],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let accentGradient = LinearGradient(
        colors: [indigo, violet],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let terminalGradient = LinearGradient(
        colors: [Color(red: 0.05, green: 0.05, blue: 0.11), Color(red: 0.09, green: 0.06, blue: 0.16)],
        startPoint: .top,
        endPoint: .bottom
    )
}

/// Живой градиентный фон экранов (адаптируется к светлой/тёмной теме).
struct AppBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Theme.indigo.opacity(0.28), Theme.violet.opacity(0.16), Color.clear]
                    : [Theme.indigo.opacity(0.14), Theme.cyan.opacity(0.10), Color.clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Theme.cyan.opacity(colorScheme == .dark ? 0.12 : 0.10))
                .frame(width: 260, height: 260)
                .blur(radius: 80)
                .offset(x: 150, y: -240)
        }
        .ignoresSafeArea()
    }
}

/// Стиль карточки.
struct CardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(colorScheme == .dark ? 0.14 : 0.7), .clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1
                            )
                    )
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.08), radius: 14, x: 0, y: 6)
            )
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardModifier(padding: padding))
    }
}

/// Градиентная кнопка основного действия.
struct GradientButtonStyle: ButtonStyle {
    var colors: [Color] = [Theme.indigo, Theme.violet]
    var isEnabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .opacity(isEnabled ? 1 : 0.4)
            )
            .shadow(color: (colors.first ?? .clear).opacity(isEnabled ? 0.35 : 0), radius: 10, x: 0, y: 5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Маленький бейдж-пилюля.
struct PillBadge: View {
    let text: String
    var color: Color = Theme.indigo

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(color.opacity(0.15)))
    }
}

/// Заголовок секции с иконкой.
struct SectionTitle: View {
    let title: String
    let systemImage: String
    var tint: Color = Theme.indigo

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(tint)
            Text(title.uppercased())
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundColor(.secondary)
                .tracking(0.6)
        }
    }
}

/// Компактная иконка в градиентном квадрате.
struct GradientIcon: View {
    let systemName: String
    var colors: [Color] = [Theme.indigo, Theme.violet]
    var size: CGFloat = 36

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: colors.first?.opacity(0.35) ?? .clear, radius: 6, x: 0, y: 3)
            )
    }
}

extension View {
    /// Тонкая анимированная обводка для активных элементов.
    func glow(_ color: Color, radius: CGFloat = 8, active: Bool = true) -> some View {
        shadow(color: active ? color.opacity(0.55) : .clear, radius: radius)
    }
}
