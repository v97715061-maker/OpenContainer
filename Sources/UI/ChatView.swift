import SwiftUI

/// Пузырь сообщения в чате.
struct ChatBubble: View {
    let message: ChatMessage
    @Environment(\.colorScheme) private var colorScheme

    private var isUser: Bool { message.role == .user }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if isUser { Spacer(minLength: 54) }

            if !isUser {
                GradientIcon(systemName: "sparkles", colors: [Theme.indigo, Theme.cyan], size: 28)
            }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
                Group {
                    if isUser {
                        Text(message.content)
                            .font(.system(size: 15))
                            .foregroundColor(.white)
                            .textSelection(.enabled)
                    } else if message.content.isEmpty && message.isStreaming {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Theme.indigo)
                            Text("Думаю…")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                    } else {
                        MarkdownMessageView(text: message.content)
                            .overlay(alignment: .bottomTrailing) {
                                if message.isStreaming {
                                    Text("▍")
                                        .font(.system(size: 13, design: .monospaced))
                                        .foregroundColor(Theme.indigo)
                                        .offset(y: 8)
                                }
                            }
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 10)
                .background(
                    Group {
                        if isUser {
                            AnyView(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(Theme.accentGradient)
                            )
                        } else {
                            AnyView(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(Color(.secondarySystemGroupedBackground))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .strokeBorder(Theme.indigo.opacity(colorScheme == .dark ? 0.25 : 0.10), lineWidth: 1)
                                    )
                            )
                        }
                    }
                )

                if !message.events.isEmpty || message.stats != nil || !message.log.isEmpty || !message.status.isEmpty {
                    AgentActivityView(
                        events: message.events,
                        changes: message.changes,
                        stats: message.stats,
                        status: message.status,
                        log: message.log,
                        isRunning: message.isStreaming
                    )
                }

                Text(message.date.formatted(.dateTime.hour().minute()))
                    .font(.caption2)
                    .foregroundColor(.secondary.opacity(0.8))
            }

            if !isUser { Spacer(minLength: 34) }
        }
    }
}

/// Экран чата с ИИ-агентом.
struct ChatView: View {
    @StateObject private var model = ChatViewModel()
    @State private var inputText = ""
    @FocusState private var inputFocused: Bool

    @AppStorage(ProviderFactory.providerTypeKey) private var providerType = "local"
    @AppStorage(ProviderFactory.selectedModelPathKey) private var selectedModelPath = ""
    @AppStorage(ProviderFactory.remoteModelKey) private var remoteModelName = ""

    private let suggestions: [(String, String)] = [
        ("Кто ты и что умеешь?", "sparkles"),
        ("Создай файл hello.txt с приветствием", "doc.badge.plus"),
        ("Напиши функцию на JavaScript", "curlybraces"),
        ("Как устроен Linux-терминал?", "terminal")
    ]

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                modelBar
                messagesArea
                if let error = model.error {
                    InfoBanner(text: error, systemImage: "exclamationmark.triangle.fill", color: Theme.rose)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 6)
                }
                inputBar
            }
        }
        .navigationTitle("Чат")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                NavigationLink {
                    SelfCheckView()
                } label: {
                    Image(systemName: "checkmark.seal")
                }
                .accessibilityLabel("Проверка приложения")
                Button {
                    model.clear()
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .disabled(model.isGenerating)
                .accessibilityLabel("Новый диалог")
            }
        }
    }

    // MARK: - Панель модели

    private var modelBar: some View {
        HStack(spacing: 10) {
            GradientIcon(
                systemName: isRemote ? "cloud.fill" : "cpu",
                colors: isRemote ? [Theme.cyan, Theme.indigo] : [Theme.violet, Theme.indigo],
                size: 34
            )
            VStack(alignment: .leading, spacing: 1) {
                Text(isRemote ? "Удалённый API" : "Локальная модель · llama.cpp")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text(modelTitle)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .lineLimit(1)
            }
            Spacer()
            NavigationLink {
                ModelsListView()
            } label: {
                Text("Модели")
                    .font(.system(.caption, design: .rounded).weight(.semibold))
                    .foregroundColor(Theme.indigo)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.indigo.opacity(0.12)))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial)
    }

    private var isRemote: Bool { providerType == "remote" }

    private var modelTitle: String {
        if isRemote {
            let name = remoteModelName.trimmingCharacters(in: .whitespacesAndNewlines)
            return name.isEmpty ? "gpt-4o-mini" : name
        }
        if !selectedModelPath.isEmpty, FileManager.default.fileExists(atPath: selectedModelPath) {
            return URL(fileURLWithPath: selectedModelPath).lastPathComponent
        }
        return ProviderFactory.activeLocalModel()?.lastPathComponent ?? "Модель не выбрана"
    }

    // MARK: - Сообщения

    private var messagesArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if !isRemote, ProviderFactory.activeLocalModel() == nil {
                        missingModelBanner
                    }
                    ForEach(model.messages) { message in
                        ChatBubble(message: message)
                    }
                    if model.messages.count == 1 {
                        suggestionChips
                    }
                    Color.clear.frame(height: 1).id("chat-bottom")
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.messages.count) { _ in scrollToBottom(proxy) }
            .onChange(of: model.messages.last?.content) { _ in scrollToBottom(proxy) }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.15)) {
            proxy.scrollTo("chat-bottom", anchor: .bottom)
        }
    }

    private var missingModelBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            InfoBanner(
                text: "Локальная модель ещё не скачана. Откройте вкладку «Модели» — приложение подберёт подходящую под память вашего iPhone.",
                systemImage: "arrow.down.circle.fill",
                color: Theme.indigo
            )
            NavigationLink {
                ModelsListView()
            } label: {
                Label("Подобрать и скачать модель", systemImage: "wand.and.stars")
            }
            .buttonStyle(GradientButtonStyle())
        }
    }

    private var suggestionChips: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Попробуйте спросить")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
                .padding(.leading, 4)
            ForEach(suggestions.indices, id: \.self) { index in
                let text = suggestions[index].0
                let icon = suggestions[index].1
                Button {
                    inputText = text
                    send()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: icon)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(Theme.indigo)
                        Text(text)
                            .font(.system(.footnote, design: .rounded).weight(.medium))
                            .foregroundColor(.primary)
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                    )
                }
                .buttonStyle(.plain)
                .disabled(model.isGenerating)
            }
        }
        .padding(.leading, 36)
    }

    // MARK: - Ввод

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Спросите что-нибудь…", text: $inputText, axis: .vertical)
                .lineLimit(1...5)
                .font(.system(size: 15))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(Color(.secondarySystemGroupedBackground))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Theme.indigo.opacity(0.20), lineWidth: 1)
                        )
                )
                .focused($inputFocused)
                .disabled(model.isGenerating)

            if model.isGenerating {
                Button {
                    model.stop()
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Theme.rose))
                        .shadow(color: Theme.rose.opacity(0.4), radius: 8, x: 0, y: 4)
                }
                .accessibilityLabel("Остановить генерацию")
            } else {
                Button {
                    send()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: canSend ? [Theme.indigo, Theme.violet] : [Color.gray.opacity(0.4), Color.gray.opacity(0.4)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                        .shadow(color: canSend ? Theme.indigo.opacity(0.45) : .clear, radius: 8, x: 0, y: 4)
                }
                .disabled(!canSend)
                .accessibilityLabel("Отправить")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !model.isGenerating
    }

    private func send() {
        let text = inputText
        guard canSend else { return }
        inputText = ""
        model.send(text)
    }
}

#Preview {
    NavigationStack {
        ChatView()
    }
}
