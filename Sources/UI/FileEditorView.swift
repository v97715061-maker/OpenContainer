import SwiftUI

/// Полноэкранный редактор текстового файла рабочей области.
struct FileEditorView: View {
    let fileURL: URL
    var onSave: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var originalText = ""
    @State private var errorMessage: String?
    @State private var loaded = false
    @State private var exportCopy: ExportCopy?
    @State private var isRunPresented = false

    private var canRun: Bool {
        CodeLanguage.detect(filename: fileURL.lastPathComponent) != nil
    }

    private var isChanged: Bool { text != originalText }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground).ignoresSafeArea()
                TextEditor(text: $text)
                    .font(.system(size: 14, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(.secondarySystemGroupedBackground))
                            .padding(8)
                    )
                    .disabled(!loaded)
            }
            .navigationTitle(fileURL.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Закрыть") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        if canRun {
                            Button {
                                if isChanged { save() }
                                isRunPresented = true
                            } label: {
                                Image(systemName: "play.fill")
                                    .foregroundColor(Theme.mint)
                            }
                            .accessibilityLabel("Запустить в песочнице")
                        }
                        Button {
                            requestExport()
                        } label: {
                            Image(systemName: "square.and.arrow.down")
                        }
                        .accessibilityLabel("Скачать в «Файлы»")
                        Button("Сохранить") { save() }
                            .font(.body.weight(.semibold))
                            .disabled(!isChanged)
                    }
                }
            }
            .onAppear(perform: load)
            .sheet(isPresented: $isRunPresented) {
                FileRunView(fileURL: fileURL)
            }
            .sheet(item: $exportCopy) { copy in
                FileExportPicker(urls: [copy.url]) {
                    exportCopy = nil
                    let directory = copy.directory
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                        WorkspaceManager.cleanupExportCopy(directory: directory)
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
    }

    private func load() {
        guard !loaded else { return }
        do {
            let content = try WorkspaceManager.readFile(at: fileURL)
            text = content
            originalText = content
            loaded = true
        } catch {
            // Файл может быть бинарным или в не-UTF8 кодировке.
            if let data = try? Data(contentsOf: fileURL) {
                let decoded = String(decoding: data, as: UTF8.self)
                text = decoded
                originalText = decoded
                loaded = true
            } else {
                errorMessage = "Не удалось открыть файл: \(error.localizedDescription)"
                loaded = true
            }
        }
    }

    private func save() {
        do {
            try WorkspaceManager.writeFile(at: fileURL, content: text)
            originalText = text
            onSave?()
        } catch {
            errorMessage = "Не удалось сохранить файл: \(error.localizedDescription)"
        }
    }

    private func requestExport() {
        do {
            let copy = try WorkspaceManager.makeExportCopy(of: fileURL)
            exportCopy = ExportCopy(url: copy.url, directory: copy.directory)
        } catch {
            errorMessage = "Не удалось подготовить файл к скачиванию: \(error.localizedDescription)"
        }
    }
}

#Preview {
    FileEditorView(fileURL: URL(fileURLWithPath: "/tmp/example.txt"))
}
