import SwiftUI
import UIKit

/// Настройки провайдера, устройства и информация о приложении.
struct SettingsView: View {
    @AppStorage(ProviderFactory.providerTypeKey) private var providerType: String = "local"
    @AppStorage(ProviderFactory.endpointKey) private var endpoint: String = "https://api.openai.com/v1/chat/completions"
    @AppStorage(ProviderFactory.apiKeyKey) private var apiKey: String = ""
    @AppStorage(ProviderFactory.remoteModelKey) private var remoteModelName: String = "gpt-4o-mini"
    @AppStorage(ProviderFactory.selectedModelPathKey) private var selectedModelPath: String = ""

    @State private var profile = DeviceProfile.current()
    @State private var installedModels: [URL] = []
    @State private var showAPIKey = false
    @State private var isFolderPickerPresented = false
    @State private var workspaceName = WorkspaceManager.currentRootName
    @State private var usingCustomFolder = WorkspaceManager.isUsingCustomFolder

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerCard
                    selfCheckSection
                    backgroundSection
                    mcpSection
                    providerSection
                    if providerType == "remote" {
                        remoteSection
                    } else {
                        localSection
                    }
                    deviceSection
                    aboutSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("Настройки")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: refresh)
        .sheet(isPresented: $isFolderPickerPresented) {
            FolderPicker(isPresented: $isFolderPickerPresented) { folder in
                if WorkspaceManager.setRoot(folder) {
                    workspaceName = WorkspaceManager.currentRootName
                    usingCustomFolder = WorkspaceManager.isUsingCustomFolder
                }
            }
        }
    }

    private var headerCard: some View {
        HStack(spacing: 14) {
            Image(systemName: "terminal.fill")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 54, height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.brandGradient)
                        .shadow(color: Theme.violet.opacity(0.4), radius: 10, x: 0, y: 5)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text("OpenContainer")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                Text("ИИ-ассистент и Linux-окружение на iPhone")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Spacer()
            PillBadge(text: "v1.3", color: Theme.violet)
        }
        .card()
    }

    private var selfCheckSection: some View {
        NavigationLink {
            SelfCheckView()
        } label: {
            HStack(spacing: 12) {
                GradientIcon(systemName: "checkmark.seal.fill", colors: [Theme.mint, Theme.cyan], size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Проверка")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundColor(.primary)
                    Text("Быстрый самотест: создать файлы, написать код, проверить и изменить")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private var backgroundSection: some View {
        NavigationLink {
            BackgroundSettingsView()
        } label: {
            HStack(spacing: 12) {
                GradientIcon(systemName: "moon.zzz.fill", colors: [Theme.violet, Theme.indigo], size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Фон и память (TrollStore)")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundColor(.primary)
                    Text("Работа при свёрнутом приложении и максимальный лимит Jetsam")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private var mcpSection: some View {
        NavigationLink {
            MCPSettingsView()
        } label: {
            HStack(spacing: 12) {
                GradientIcon(systemName: "server.rack", colors: [Theme.cyan, Theme.violet], size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("MCP-серверы")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .foregroundColor(.primary)
                    Text("Подключение внешних инструментов по ссылке: агент сможет их вызывать")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private var providerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Провайдер", systemImage: "switch.2", tint: Theme.indigo)
            Picker("Тип провайдера", selection: $providerType) {
                Label("Локальная модель", systemImage: "cpu").tag("local")
                Label("API", systemImage: "cloud").tag("remote")
            }
            .pickerStyle(.segmented)
            Text(providerType == "local"
                 ? "Модель .gguf работает полностью офлайн на устройстве через llama.cpp."
                 : "Запросы уходят на OpenAI-совместимый сервер (OpenAI, DeepSeek, OpenRouter, локальный сервер).")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .card()
    }

    private var localSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(title: "Локальная модель", systemImage: "cpu", tint: Theme.violet)
                Spacer()
                NavigationLink {
                    ModelsListView()
                } label: {
                    Text("Управление")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(Theme.indigo)
                }
            }

            if let url = ProviderFactory.activeLocalModel() {
                HStack(spacing: 10) {
                    GradientIcon(systemName: "brain", colors: [Theme.violet, Theme.indigo], size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(url.lastPathComponent)
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .lineLimit(2)
                        Text("Активна · \(SizeFormat.text(ModelsDirectory.size(of: url)))")
                            .font(.caption2)
                            .foregroundColor(Theme.mint)
                    }
                    Spacer()
                }
            } else {
                InfoBanner(
                    text: "Модель не выбрана. Откройте «Модели» — рекомендованная модель подберётся по объёму RAM и лимиту jetsam.",
                    systemImage: "exclamationmark.circle.fill",
                    color: Theme.amber
                )
            }

            if installedModels.count > 1 {
                Menu {
                    ForEach(installedModels, id: \.path) { url in
                        Button {
                            select(url)
                        } label: {
                            if url.path == selectedModelPath {
                                Label(url.lastPathComponent, systemImage: "checkmark")
                            } else {
                                Text(url.lastPathComponent)
                            }
                        }
                    }
                } label: {
                    Label("Сменить активную модель (\(installedModels.count))", systemImage: "arrow.left.arrow.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(Theme.indigo)
                }
            }
        }
        .card()
    }

    private var remoteSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "API", systemImage: "cloud.fill", tint: Theme.cyan)

            labeledField("Endpoint (chat/completions)", text: $endpoint, keyboard: .URL)
            labeledField("Модель", text: $remoteModelName, keyboard: .default)

            VStack(alignment: .leading, spacing: 6) {
                Text("API ключ")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                HStack {
                    Group {
                        if showAPIKey {
                            TextField("sk-…", text: $apiKey)
                        } else {
                            SecureField("sk-…", text: $apiKey)
                        }
                    }
                    .font(.system(.footnote, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    Button {
                        showAPIKey.toggle()
                    } label: {
                        Image(systemName: showAPIKey ? "eye.slash" : "eye")
                            .foregroundColor(.secondary)
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.tertiarySystemGroupedBackground))
                )
            }

            Text("Ключ хранится локально в UserDefaults и отправляется только на указанный endpoint.")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .card()
    }

    private func labeledField(_ title: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
            TextField(title, text: text)
                .font(.system(.footnote, design: .monospaced))
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(.tertiarySystemGroupedBackground))
                )
        }
    }

    private var deviceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "Устройство", systemImage: "iphone", tint: Theme.cyan)
            InfoRow(title: "Модель", value: profile.deviceName)
            InfoRow(title: "Идентификатор", value: profile.deviceIdentifier)
            InfoRow(title: "Ядер CPU", value: "\(profile.cpuCount)")
            InfoRow(title: "Всего RAM", value: SizeFormat.text(profile.totalRAM))
            InfoRow(title: "Оценка лимита jetsam", value: "≈ \(SizeFormat.text(profile.estimatedJetsamLimit))", valueColor: Theme.amber)
            InfoRow(title: "Занято приложением", value: SizeFormat.text(profile.currentFootprint))
            InfoRow(title: "Доступно под модель", value: SizeFormat.text(profile.memoryBudget), valueColor: Theme.mint)
            Divider()
            InfoRow(title: "Рабочая область", value: workspaceName)
            HStack(spacing: 10) {
                Button {
                    isFolderPickerPresented = true
                } label: {
                    Label("Выбрать папку в «Файлах»", systemImage: "folder.badge.plus")
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(Theme.indigo)
                }
                Spacer()
                if usingCustomFolder {
                    Button("Сброс") {
                        WorkspaceManager.resetRoot()
                        workspaceName = WorkspaceManager.currentRootName
                        usingCustomFolder = WorkspaceManager.isUsingCustomFolder
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(Theme.rose)
                }
            }
            InfoRow(title: "Моделей установлено", value: "\(installedModels.count)")
        }
        .card()
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "О приложении", systemImage: "info.circle.fill", tint: Theme.violet)
            InfoRow(title: "Версия", value: "1.3 (build 10)")
            InfoRow(title: "Движок LLM", value: "llama.cpp · Metal/CPU")
            InfoRow(title: "Терминал", value: "встроенный ocsh (JavaScriptCore)")
            InfoRow(title: "Сборка", value: "без кодсайна · CI")
            Divider()
            Link(destination: URL(string: "https://github.com/v97715061-maker/OpenContainer")!) {
                Label("Репозиторий проекта", systemImage: "link")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(Theme.indigo)
            }
        }
        .card()
    }

    private func select(_ url: URL) {
        ProviderFactory.selectLocalModel(url)
        selectedModelPath = url.path
        providerType = "local"
        DispatchQueue.global(qos: .utility).async {
            LocalLlamaEngine.shared.unload()
        }
    }

    private func refresh() {
        profile = DeviceProfile.current()
        installedModels = ModelsDirectory.installedModels()
        workspaceName = WorkspaceManager.currentRootName
        usingCustomFolder = WorkspaceManager.isUsingCustomFolder
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
}
