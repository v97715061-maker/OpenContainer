import SwiftUI
import UniformTypeIdentifiers

/// Файл, открытый в редакторе.
struct FileToEdit: Identifiable {
    let url: URL
    var id: String { url.path }
}

/// Браузер рабочих файлов с выбором папки из приложения «Файлы».
struct FileBrowserView: View {
    @State private var root: URL = WorkspaceManager.currentRoot
    @State private var currentDirectory: URL = WorkspaceManager.currentRoot
    @State private var items: [URL] = []
    @State private var isPickerPresented = false
    @State private var editingFile: FileToEdit?
    @State private var exportCopy: ExportCopy?
    @State private var codeActionFile: FileToEdit?
    @State private var runningFile: FileToEdit?
    @State private var showNewFileAlert = false
    @State private var showNewFolderAlert = false
    @State private var newFileName = ""
    @State private var newFolderName = ""
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                workspaceHeader
                if items.isEmpty {
                    emptyState
                } else {
                    fileList
                }
            }
        }
        .navigationTitle("Рабочие файлы")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button { showNewFileAlert = true } label: { Label("Новый файл", systemImage: "doc.badge.plus") }
                    Button { showNewFolderAlert = true } label: { Label("Новая папка", systemImage: "folder.badge.plus") }
                    Divider()
                    Button { isPickerPresented = true } label: { Label("Выбрать папку в «Файлах»", systemImage: "folder.badge.gearshape") }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(Theme.accentGradient)
                }
            }
        }
        .onAppear {
            root = WorkspaceManager.currentRoot
            if !FileManager.default.fileExists(atPath: currentDirectory.path) {
                currentDirectory = root
            }
            reload()
        }
        .sheet(isPresented: $isPickerPresented) {
            FolderPicker(isPresented: $isPickerPresented) { folder in
                handleFolderPick(folder)
            }
        }
        .alert("Новый файл", isPresented: $showNewFileAlert) {
            TextField("например, script.js", text: $newFileName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Создать") { createFile() }
            Button("Отмена", role: .cancel) { newFileName = "" }
        } message: {
            Text("Файл будет создан в \(relativePath(of: currentDirectory))")
        }
        .alert("Новая папка", isPresented: $showNewFolderAlert) {
            TextField("имя папки", text: $newFolderName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Создать") { createFolder() }
            Button("Отмена", role: .cancel) { newFolderName = "" }
        } message: {
            Text("Папка будет создана в \(relativePath(of: currentDirectory))")
        }
        .sheet(item: $editingFile) { file in
            FileEditorView(fileURL: file.url) {
                reload()
            }
        }
        .sheet(item: $exportCopy) { copy in
            FileExportPicker(urls: [copy.url]) {
                finishExport(copy)
            }
        }
        .sheet(item: $runningFile) { file in
            FileRunView(fileURL: file.url)
        }
        .confirmationDialog(
            codeActionFile.map { "Файл \($0.url.lastPathComponent)" } ?? "",
            isPresented: Binding(
                get: { codeActionFile != nil },
                set: { if !$0 { codeActionFile = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let file = codeActionFile {
                Button {
                    codeActionFile = nil
                    runningFile = file
                } label: {
                    Label("Запустить в песочнице", systemImage: "play.circle.fill")
                }
                Button {
                    codeActionFile = nil
                    editingFile = file
                } label: {
                    Label("Открыть в редакторе", systemImage: "pencil")
                }
                Button {
                    codeActionFile = nil
                    requestExport(file.url)
                } label: {
                    Label("Скачать в «Файлы»", systemImage: "square.and.arrow.down")
                }
                Button("Отмена", role: .cancel) {
                    codeActionFile = nil
                }
            }
        }
        .alert("Ошибка", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var workspaceHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                GradientIcon(systemName: "folder.fill", colors: [Theme.indigo, Theme.violet], size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(root.lastPathComponent)
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .lineLimit(1)
                    Text(WorkspaceManager.isUsingCustomFolder ? "Папка из «Файлов»" : "Стандартная папка · Documents")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button {
                    isPickerPresented = true
                } label: {
                    Label("Выбрать", systemImage: "folder.badge.plus")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(Theme.indigo)
            }

            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .font(.caption.weight(.bold))
                    .foregroundColor(canGoUp ? Theme.indigo : .secondary.opacity(0.4))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        Button {
                            goTo(root)
                        } label: {
                            Text("/").font(.system(.caption, design: .monospaced).weight(.semibold))
                        }
                        .buttonStyle(.plain)
                        ForEach(pathComponents, id: \.self) { component in
                            Text("/").font(.system(.caption, design: .monospaced)).foregroundColor(.secondary)
                            Text(component)
                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                                .foregroundColor(.primary)
                        }
                    }
                }
                Spacer()
                if canGoUp {
                    Button {
                        goUp()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.caption.weight(.bold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                if WorkspaceManager.isUsingCustomFolder {
                    Button("Сброс") { resetRoot() }
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(Theme.rose)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var fileList: some View {
        List {
            ForEach(items, id: \.path) { url in
                let isDirectory = WorkspaceManager.isDirectory(url)
                let canRun = !isDirectory && CodeLanguage.detect(filename: url.lastPathComponent) != nil
                HStack(spacing: 8) {
                    Button {
                        if isDirectory {
                            goTo(url)
                        } else if canRun {
                            codeActionFile = FileToEdit(url: url)
                        } else {
                            editingFile = FileToEdit(url: url)
                        }
                    } label: {
                        fileRow(url)
                    }
                    .buttonStyle(.plain)

                    if !isDirectory {
                        if canRun {
                            Button {
                                runningFile = FileToEdit(url: url)
                            } label: {
                                Label("Запустить", systemImage: "play.fill")
                                    .labelStyle(.iconOnly)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(Theme.mint)
                                    .padding(8)
                                    .background(Circle().fill(Theme.mint.opacity(0.14)))
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Запустить \(url.lastPathComponent) в песочнице")
                        }
                        Button {
                            requestExport(url)
                        } label: {
                            Label("Скачать", systemImage: "square.and.arrow.down")
                                .labelStyle(.iconOnly)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(Theme.indigo)
                                .padding(8)
                                .background(Circle().fill(Theme.indigo.opacity(0.12)))
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Скачать \(url.lastPathComponent)")
                    }
                }
                .listRowBackground(Color(.secondarySystemGroupedBackground))
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) {
                        delete(url)
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                    if !isDirectory {
                        if canRun {
                            Button {
                                runningFile = FileToEdit(url: url)
                            } label: {
                                Label("Запустить", systemImage: "play.fill")
                            }
                            .tint(Theme.mint)
                        }
                        Button {
                            requestExport(url)
                        } label: {
                            Label("Скачать", systemImage: "square.and.arrow.down")
                        }
                        .tint(Theme.indigo)
                    }
                }
                .contextMenu {
                    if isDirectory {
                        Button { goTo(url) } label: { Label("Открыть", systemImage: "folder") }
                    } else {
                        if canRun {
                            Button { runningFile = FileToEdit(url: url) } label: { Label("Запустить в песочнице", systemImage: "play.circle.fill") }
                        }
                        Button { editingFile = FileToEdit(url: url) } label: { Label("Редактировать", systemImage: "pencil") }
                        Button { requestExport(url) } label: { Label("Скачать в «Файлы»", systemImage: "square.and.arrow.down") }
                    }
                    Button(role: .destructive) { delete(url) } label: { Label("Удалить", systemImage: "trash") }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .refreshable { reload() }
    }

    private func fileRow(_ url: URL) -> some View {
        let isDir = WorkspaceManager.isDirectory(url)
        return HStack(spacing: 12) {
            Image(systemName: isDir ? "folder.fill" : iconName(for: url))
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(isDir ? Theme.indigo : Theme.violet)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(url.lastPathComponent)
                    .font(.system(.subheadline, design: .rounded).weight(.medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(isDir ? "Папка" : SizeFormat.text(ModelsDirectory.size(of: url)))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer()
            Image(systemName: isDir ? "chevron.right" : "pencil")
                .font(.caption2.weight(.semibold))
                .foregroundColor(.secondary.opacity(0.6))
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            EmptyStateView(
                title: "Папка пуста",
                systemImage: "folder",
                message: "Создайте файл здесь или выберите другую папку в приложении «Файлы»"
            )
            HStack(spacing: 12) {
                Button {
                    showNewFileAlert = true
                } label: {
                    Label("Новый файл", systemImage: "doc.badge.plus")
                }
                .buttonStyle(GradientButtonStyle())
                Button {
                    isPickerPresented = true
                } label: {
                    Label("Выбрать папку", systemImage: "folder.badge.plus")
                        .font(.system(.subheadline, design: .rounded).weight(.semibold))
                        .foregroundColor(Theme.indigo)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Theme.indigo.opacity(0.12))
                        )
                }
            }
            .padding(.bottom, 40)
        }
    }

    // MARK: - Навигация и действия

    private var pathComponents: [String] {
        relativePath(of: currentDirectory)
            .split(separator: "/")
            .map(String.init)
            .filter { $0 != "." && !$0.isEmpty }
    }

    private var canGoUp: Bool {
        currentDirectory.standardizedFileURL != root.standardizedFileURL
    }

    private func relativePath(of url: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let fullPath = url.standardizedFileURL.path
        guard fullPath.hasPrefix(rootPath) else { return "/" }
        let rest = String(fullPath.dropFirst(rootPath.count))
        return rest.isEmpty ? "/" : rest
    }

    private func reload() {
        // Активируем доступ к security-scoped папке перед чтением.
        _ = root.startAccessingSecurityScopedResource()
        do {
            let keys: [URLResourceKey] = [.isDirectoryKey]
            let urls = try FileManager.default.contentsOfDirectory(
                at: currentDirectory,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles]
            )
            items = urls.sorted { lhs, rhs in
                let lhsDir = WorkspaceManager.isDirectory(lhs)
                let rhsDir = WorkspaceManager.isDirectory(rhs)
                if lhsDir != rhsDir { return lhsDir }
                return lhs.lastPathComponent.localizedCaseInsensitiveCompare(rhs.lastPathComponent) == .orderedAscending
            }
        } catch {
            items = []
            errorMessage = "Не удалось прочитать папку: \(error.localizedDescription)"
        }
    }

    private func goTo(_ url: URL) {
        currentDirectory = url
        reload()
    }

    private func goUp() {
        guard canGoUp else { return }
        goTo(currentDirectory.deletingLastPathComponent())
    }

    private func createFile() {
        let name = newFileName.trimmingCharacters(in: .whitespacesAndNewlines)
        newFileName = ""
        guard !name.isEmpty else { return }
        do {
            let target = currentDirectory.appendingPathComponent(name)
            try WorkspaceManager.writeFile(at: target, content: "")
            reload()
            editingFile = FileToEdit(url: target)
        } catch {
            errorMessage = "Ошибка создания файла: \(error.localizedDescription)"
        }
    }

    private func createFolder() {
        let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        newFolderName = ""
        guard !name.isEmpty else { return }
        do {
            let target = currentDirectory.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            reload()
        } catch {
            errorMessage = "Ошибка создания папки: \(error.localizedDescription)"
        }
    }

    private func delete(_ url: URL) {
        do {
            try WorkspaceManager.deleteFile(at: url)
            reload()
        } catch {
            errorMessage = "Ошибка удаления: \(error.localizedDescription)"
        }
    }

    private func requestExport(_ url: URL) {
        do {
            let copy = try WorkspaceManager.makeExportCopy(of: url)
            exportCopy = ExportCopy(url: copy.url, directory: copy.directory)
        } catch {
            errorMessage = "Не удалось подготовить файл к скачиванию: \(error.localizedDescription)"
        }
    }

    private func finishExport(_ copy: ExportCopy) {
        exportCopy = nil
        let directory = copy.directory
        // Даём системному пикеру время закончить копирование, затем чистим временную папку.
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            WorkspaceManager.cleanupExportCopy(directory: directory)
        }
    }

    private func handleFolderPick(_ folder: URL) {
        if WorkspaceManager.setRoot(folder) {
            root = WorkspaceManager.currentRoot
            currentDirectory = root
            reload()
        } else {
            errorMessage = "Не удалось сохранить доступ к выбранной папке"
        }
    }

    private func resetRoot() {
        WorkspaceManager.resetRoot()
        root = WorkspaceManager.currentRoot
        currentDirectory = root
        reload()
    }

    private func iconName(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "swift": return "swift"
        case "js", "mjs", "jsx", "ts", "tsx", "py", "pyw": return "curlybraces"
        case "json": return "curlybraces.square"
        case "md", "txt": return "doc.text"
        case "sh", "bash", "zsh": return "terminal"
        case "html", "htm", "css": return "globe"
        default: return "doc"
        }
    }
}

#Preview {
    NavigationStack {
        FileBrowserView()
    }
}
