import SwiftUI

/// Браузер рабочих файлов пользователя.
struct FileBrowserView: View {
    @State private var files: [URL] = []
    @State private var isLoading = false
    @State private var newFileName = ""
    @State private var newFileContent = ""
    @State private var message: String?

    var body: some View {
        VStack {
            if files.isEmpty {
                ContentUnavailableView(
                    "Нет файлов",
                    systemImage: "doc",
                    description: Text("Создайте первый файл в рабочей области")
                )
            } else {
                List(files, id: \.path) { url in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(url.lastPathComponent)
                            .font(.headline)
                        Text(url.path)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        readFile(url)
                    }
                }
            }

            if isLoading {
                ProgressView("Загрузка...").padding()
            }

            if let message {
                Text(message)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.horizontal)
            }

            VStack(spacing: 8) {
                TextField("Имя файла", text: $newFileName)
                    .textFieldStyle(.roundedBorder)
                TextField("Содержимое", text: $newFileContent, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(3...6)
                Button("Создать файл") {
                    createFile()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()
        }
        .navigationTitle("Рабочие файлы")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reloadFiles)
    }

    private func reloadFiles() {
        isLoading = true
        DispatchQueue.global().async {
            do {
                let urls = try WorkspaceManager.listFiles()
                    .sorted { $0.lastPathComponent < $1.lastPathComponent }
                DispatchQueue.main.async {
                    self.files = urls
                    self.isLoading = false
                }
            } catch {
                DispatchQueue.main.async {
                    self.message = "Ошибка чтения: \(error.localizedDescription)"
                    self.isLoading = false
                }
            }
        }
    }

    private func createFile() {
        guard !newFileName.isEmpty else { return }
        do {
            try WorkspaceManager.writeFile(named: newFileName, content: newFileContent)
            message = "Файл \(newFileName) создан"
            newFileName = ""
            newFileContent = ""
            reloadFiles()
        } catch {
            message = "Ошибка создания: \(error.localizedDescription)"
        }
    }

    private func readFile(_ url: URL) {
        do {
            let content = try WorkspaceManager.readFile(at: url)
            message = "Содержимое \(url.lastPathComponent):\n\(content.prefix(200))"
        } catch {
            message = "Ошибка чтения: \(error.localizedDescription)"
        }
    }
}

#Preview {
    NavigationStack {
        FileBrowserView()
    }
}
