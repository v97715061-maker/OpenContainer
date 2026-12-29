import SwiftUI

/// Разделы приложения.
enum AppTab: Hashable {
    case chat, models, terminal, files, settings
}

struct ContentView: View {
    @State private var selectedTab: AppTab = .chat

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack { ChatView() }
                .tabItem { Label("Чат", systemImage: "bubble.left.and.bubble.right.fill") }
                .tag(AppTab.chat)

            NavigationStack { ModelsListView() }
                .tabItem { Label("Модели", systemImage: "brain.head.profile") }
                .tag(AppTab.models)

            NavigationStack { TerminalView() }
                .tabItem { Label("Linux", systemImage: "terminal.fill") }
                .tag(AppTab.terminal)

            NavigationStack { FileBrowserView() }
                .tabItem { Label("Файлы", systemImage: "folder.fill") }
                .tag(AppTab.files)

            NavigationStack { SettingsView() }
                .tabItem { Label("Настройки", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .tint(Theme.indigo)
    }
}

#Preview {
    ContentView()
}
