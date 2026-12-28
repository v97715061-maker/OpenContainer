import Foundation
import SwiftUI

/// Сообщение в чате.
struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let role: Role
    let content: String
    let date: Date

    enum Role: String, CaseIterable {
        case user, assistant, system
    }

    static func user(_ content: String) -> ChatMessage {
        ChatMessage(role: .user, content: content, date: .init())
    }

    static func assistant(_ content: String) -> ChatMessage {
        ChatMessage(role: .assistant, content: content, date: .init())
    }
}

/// Пузырь сообщения.
struct ChatBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.role == .user {
                Spacer(minLength: 50)
            }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                Text(message.content)
                    .padding(10)
                    .background(message.role == .user ? Color.blue : Color(.secondarySystemBackground))
                    .foregroundColor(message.role == .user ? .white : .primary)
                    .cornerRadius(12)

                Text(message.date.formatted(.dateTime.hour().minute()))
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            if message.role == .assistant {
                Spacer(minLength: 50)
            }
        }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }
}

/// Экран чата с агентом.
struct ChatView: View {
    @State private var messages: [ChatMessage] = [
        .assistant("Привет! Я OpenContainer-агент. Задавайте вопрос или опишите задачу, которую нужно выполнить.")
    ]
    @State private var inputText = ""
    @State private var isLoading = false
    @State private var error: String?

    private let agentLoop: AgentLoop

    init(agentLoop: AgentLoop? = nil) {
        if let agentLoop {
            self.agentLoop = agentLoop
        } else {
            let provider = LocalLlamaProvider(
                name: "Local Llama",
                modelURL: URL(fileURLWithPath: "")
            )
            self.agentLoop = AgentLoop(llmProvider: provider)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if messages.isEmpty {
                ContentUnavailableView(
                    "Нет сообщений",
                    systemImage: "bubble.left.and.bubble.right",
                    description: Text("Напишите первое сообщение")
                )
            } else {
                List {
                    ForEach(messages) { message in
                        ChatBubble(message: message)
                    }
                }
                .listStyle(.plain)
            }

            if isLoading {
                HStack {
                    ProgressView()
                    Text("Генерация ответа...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(8)
                .background(Color(.systemBackground))
            }

            if let error {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(8)
                .background(Color.orange.opacity(0.1))
            }

            HStack(spacing: 8) {
                TextField("Введите сообщение...", text: $inputText, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                    .disabled(isLoading)

                Button(action: { Task { await send() } }) {
                    Image(systemName: "paperplane.fill")
                }
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
                .buttonStyle(.borderedProminent)
            }
            .padding()
        }
        .navigationTitle("Чат")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func send() async {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        messages.append(.user(text))
        inputText = ""
        isLoading = true
        error = nil

        defer { isLoading = false }

        do {
            let response = try await agentLoop.handleRequest(text)
            messages.append(.assistant(response))
        } catch {
            self.error = error.localizedDescription
        }
    }
}

#Preview {
    NavigationStack {
        ChatView()
    }
}
