import SwiftUI

/// Экран запуска/проверки файла с кодом в встроенной песочнице.
struct FileRunView: View {
    let fileURL: URL
    @Environment(\.dismiss) private var dismiss
    @State private var result: ExecutionResult?
    @State private var isRunning = false

    private var language: CodeLanguage {
        CodeLanguage.detect(filename: fileURL.lastPathComponent) ?? .javascript
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.055, green: 0.06, blue: 0.10).ignoresSafeArea()
                VStack(alignment: .leading, spacing: 14) {
                    header
                    runButton
                    outputView
                }
                .padding(16)
            }
            .navigationTitle(fileURL.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Закрыть") { dismiss() }
                        .foregroundColor(Theme.cyan)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        run()
                    } label: {
                        Image(systemName: "play.fill")
                    }
                    .disabled(isRunning)
                    .accessibilityLabel("Запустить снова")
                }
            }
            .onAppear {
                if result == nil { run() }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: language.isExecutable ? "play.circle.fill" : "checkmark.seal.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(Theme.cyan)
            VStack(alignment: .leading, spacing: 2) {
                Text(fileURL.lastPathComponent)
                    .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Text(language.isExecutable
                     ? "\(language.displayName) · запуск в песочнице"
                     : "\(language.displayName) · проверка синтаксиса")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(.white.opacity(0.55))
            }
            Spacer()
            if let result {
                PillBadge(
                    text: result.exitCode == 0 ? "OK" : "Ошибка",
                    color: result.exitCode == 0 ? Theme.mint : Theme.rose
                )
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.06))
        )
    }

    private var runButton: some View {
        Button {
            run()
        } label: {
            HStack(spacing: 8) {
                if isRunning {
                    ProgressView().controlSize(.small).tint(.white)
                    Text("Выполняется…")
                } else {
                    Image(systemName: "play.fill")
                    Text(language.isExecutable ? "Запустить" : "Проверить синтаксис")
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(GradientButtonStyle(colors: [Theme.cyan, Theme.indigo], isEnabled: !isRunning))
        .disabled(isRunning)
    }

    private var outputView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if let result {
                    if !result.stdout.isEmpty {
                        outputBlock(title: "STDOUT", text: result.stdout, color: Color(white: 0.88))
                    }
                    if !result.stderr.isEmpty {
                        outputBlock(title: "STDERR", text: result.stderr, color: Theme.rose)
                    }
                    Text("Код выхода: \(result.exitCode)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundColor(.white.opacity(0.45))
                    if language == .python {
                        Text("Python выполняется встроенным интерпретатором (базовое подмножество языка).")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(.white.opacity(0.4))
                    }
                } else if isRunning {
                    Text("Запуск…")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.35))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.cyan.opacity(0.2), lineWidth: 1)
                )
        )
    }

    private func outputBlock(title: String, text: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.4))
            Text(text)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundColor(color)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.04))
        )
    }

    private func run() {
        guard !isRunning else { return }
        isRunning = true
        result = nil
        DispatchQueue.main.async {
            result = CodeExecutor.runFile(at: fileURL)
            isRunning = false
        }
    }
}
