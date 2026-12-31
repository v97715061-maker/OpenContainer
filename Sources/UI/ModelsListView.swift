import SwiftUI

/// Экран управления моделями: профиль устройства, рекомендация, каталог и загрузки.
struct ModelsListView: View {
    @StateObject private var hub = HubManager()
    @State private var profile = DeviceProfile.current()
    @State private var showAllModels = false
    @State private var customURL = ""
    @State private var customURLError: String?

    @AppStorage(ProviderFactory.selectedModelPathKey) private var selectedModelPath = ""
    @AppStorage(ProviderFactory.providerTypeKey) private var providerType = "local"

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    DeviceCardView(profile: profile) {
                        refreshProfile()
                    }

                    downloadSection
                    AgentProfileCard()
                    catalogSection
                    customURLSection
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("Модели")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            hub.refreshLocalModels()
            refreshProfile()
        }
        .onChange(of: hub.finishedFileName) { name in
            guard let name else { return }
            let url = ModelsDirectory.url.appendingPathComponent(name)
            let currentMissing = selectedModelPath.isEmpty || !FileManager.default.fileExists(atPath: selectedModelPath)
            if currentMissing, !ProviderFactory.isRemote {
                selectModel(url)
            }
            refreshProfile()
        }
        .onChange(of: hub.lastError) { _ in
            refreshProfile()
        }
    }

    // MARK: - Секции

    @ViewBuilder
    private var downloadSection: some View {
        if let active = hub.active {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "Загрузка", systemImage: "arrow.down.circle.fill", tint: Theme.indigo)
                DownloadCardView(
                    info: active,
                    onPause: { hub.pauseDownload() },
                    onResume: { hub.resumeDownload() },
                    onCancel: { hub.cancelDownload() }
                )
            }
        }
        if let error = hub.lastError {
            InfoBanner(text: error, systemImage: "exclamationmark.triangle.fill", color: Theme.amber)
        }
        if let error = customURLError {
            InfoBanner(text: error, systemImage: "exclamationmark.triangle.fill", color: Theme.rose)
        }
    }

    private var catalogSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(title: "Каталог моделей", systemImage: "square.grid.2x2.fill", tint: Theme.violet)
                Spacer()
                Toggle(isOn: $showAllModels) {
                    Text("Все")
                        .font(.caption.weight(.semibold))
                }
                .toggleStyle(.switch)
                .labelsHidden()
                .scaleEffect(0.8)
            }

            if !installedModels.isEmpty {
                HStack {
                    Text("Установлены")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("\(installedModels.count) шт.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }

            ForEach(displayedModels) { model in
                ModelRowView(
                    model: model,
                    verdict: profile.verdict(for: model),
                    isInstalled: hub.isInstalled(model),
                    isActive: isActiveModel(model),
                    activeDownload: hub.active,
                    onDownload: { hub.download(model) },
                    onSelect: {
                        if let url = hub.localURL(for: model) { selectModel(url) }
                    },
                    onDelete: { delete(model) }
                )
            }

            if displayedModels.isEmpty {
                InfoBanner(
                    text: "Для вашего устройства пока нет подходящих моделей в фильтре. Включите переключатель «Все», чтобы увидеть весь каталог.",
                    systemImage: "info.circle.fill",
                    color: Theme.indigo
                )
            }
        }
    }

    private var customURLSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Своя ссылка на .gguf", systemImage: "link", tint: Theme.cyan)
            HStack(spacing: 8) {
                TextField("https://huggingface.co/.../model.gguf", text: $customURL)
                    .font(.system(.footnote, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(.tertiarySystemGroupedBackground))
                    )
                Button {
                    startCustomDownload()
                } label: {
                    Image(systemName: "arrow.down")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.accentGradient)
                        )
                        .opacity(customURL.trimmingCharacters(in: .whitespaces).isEmpty || hub.active != nil ? 0.4 : 1)
                }
                .disabled(customURL.trimmingCharacters(in: .whitespaces).isEmpty || hub.active != nil)
            }
            Text("Подойдёт прямая ссылка на файл .gguf (например, с Hugging Face). Файл сохранится в Application Support/Models.")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Divider()
            Text("Модели хранятся в Application Support/Models и загружаются потоково через URLSession — без буферизации в памяти.")
                .font(.caption2)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 8)
    }

    // MARK: - Данные

    private var installedModels: [URL] { hub.installedModels }

    private var displayedModels: [CatalogModel] {
        let available = ModelCatalog.all.filter { profile.verdict(for: $0) != .tooBig }
        let list = showAllModels ? ModelCatalog.all : available
        // Сначала рекомендуемая и помещающиеся, затем по возрастанию размера.
        return list.sorted { lhs, rhs in
            if lhs.id == profile.recommendedModel?.id { return true }
            if rhs.id == profile.recommendedModel?.id { return false }
            return lhs.sizeBytes < rhs.sizeBytes
        }
    }

    private func isActiveModel(_ model: CatalogModel) -> Bool {
        guard !ProviderFactory.isRemote, let url = hub.localURL(for: model) else { return false }
        if !selectedModelPath.isEmpty {
            return url.path == selectedModelPath
        }
        return ProviderFactory.activeLocalModel()?.path == url.path
    }

    // MARK: - Действия

    private func refreshProfile() {
        profile = DeviceProfile.current()
    }

    private func selectModel(_ url: URL) {
        ProviderFactory.selectLocalModel(url)
        selectedModelPath = url.path
        providerType = "local"
        DispatchQueue.global(qos: .utility).async {
            LocalLlamaEngine.shared.unload()
        }
        refreshProfile()
    }

    private func delete(_ model: CatalogModel) {
        guard let url = hub.localURL(for: model) else { return }
        do {
            try hub.deleteLocalModel(at: url)
            if selectedModelPath == url.path {
                selectedModelPath = ""
            }
            refreshProfile()
        } catch {
            hub.lastError = "Не удалось удалить модель: \(error.localizedDescription)"
        }
    }

    private func startCustomDownload() {
        let raw = customURL.trimmingCharacters(in: .whitespacesAndNewlines)
        customURLError = nil
        guard let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            customURLError = "Укажите корректную ссылку http(s) на файл .gguf"
            return
        }
        let fileName = url.lastPathComponent
        guard fileName.lowercased().hasSuffix(".gguf") else {
            customURLError = "Ссылка должна вести на файл с расширением .gguf"
            return
        }
        hub.download(url: url, fileName: fileName)
        customURL = ""
    }
}

#Preview {
    NavigationStack {
        ModelsListView()
    }
}
