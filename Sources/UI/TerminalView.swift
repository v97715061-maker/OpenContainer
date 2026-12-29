import SwiftUI

/// Экран встроенного Linux-окружения (терминал).
struct TerminalView: View {
    @StateObject private var session = TerminalSession()
    @State private var input = ""
    @FocusState private var inputFocused: Bool

    private let quickCommands: [(String, String)] = [
        ("ls -l", "list.fill"), ("fetch", "sparkles"), ("help", "questionmark.circle"),
        ("free", "memorychip"), ("tree", "tree"), ("js \"console.log(6*7)\"", "curlybraces")
    ]

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                statusStrip
                terminalBody
                quickBar
                inputBar
            }
        }
        .navigationTitle("Linux-окружение")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    session.clear()
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("Очистить терминал")
            }
        }
    }

    private var statusStrip: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Theme.mint.opacity(0.2)).frame(width: 30, height: 30)
                Circle().fill(Theme.mint).frame(width: 9, height: 9)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("opencontainer · Linux sandbox")
                    .font(.system(.footnote, design: .monospaced).weight(.semibold))
                Text("aarch64 · без Process/QEMU · рабочая область: \(session.shell.fs.root.lastPathComponent)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            PillBadge(text: session.shell.cwd, color: Theme.cyan)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private var terminalBody: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(session.lines) { line in
                        lineView(line)
                    }
                    Color.clear.frame(height: 1).id("terminal-bottom")
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: 0)
                    .fill(Theme.terminalGradient)
                    .overlay(
                        LinearGradient(
                            colors: [Theme.cyan.opacity(0.06), .clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .onChange(of: session.lines.count) { _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("terminal-bottom", anchor: .bottom)
                }
            }
            .onTapGesture { inputFocused = true }
        }
    }

    @ViewBuilder
    private func lineView(_ line: TerminalLine) -> some View {
        switch line.kind {
        case .command:
            Text(line.text)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(Theme.cyan)
                .textSelection(.enabled)
        case .output:
            Text(line.text)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(Color(white: 0.90))
                .textSelection(.enabled)
        case .error:
            Text(line.text)
                .font(.system(size: 13, design: .monospaced))
                .foregroundColor(Color(red: 1.0, green: 0.52, blue: 0.58))
                .textSelection(.enabled)
        case .system:
            Text(line.text)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(Theme.violet.opacity(0.95))
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.violet.opacity(0.12))
                )
                .textSelection(.enabled)
        }
    }

    private var quickBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(quickCommands.indices, id: \.self) { index in
                    let command = quickCommands[index].0
                    let icon = quickCommands[index].1
                    Button {
                        run(command)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: icon).font(.caption2.weight(.bold))
                            Text(command)
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .lineLimit(1)
                        }
                        .foregroundColor(Theme.cyan)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .fill(Theme.cyan.opacity(0.12))
                                .overlay(Capsule().strokeBorder(Theme.cyan.opacity(0.3), lineWidth: 1))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color(.secondarySystemBackground))
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            Button {
                if let previous = session.previousHistory() { input = previous }
            } label: {
                Image(systemName: "chevron.up")
            }
            .foregroundColor(.secondary)
            .accessibilityLabel("Предыдущая команда")

            HStack(spacing: 6) {
                Text("$")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundColor(Theme.mint)
                TextField("команда…", text: $input)
                    .font(.system(size: 14, design: .monospaced))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.send)
                    .focused($inputFocused)
                    .onSubmit { run(input) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(.tertiarySystemGroupedBackground))
            )

            Button {
                run(input)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Theme.accentGradient)
                    .opacity(input.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
            }
            .accessibilityLabel("Выполнить")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func run(_ command: String) {
        session.submit(command)
        input = ""
        inputFocused = true
    }
}

#Preview {
    NavigationStack {
        TerminalView()
    }
}
