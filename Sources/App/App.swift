import SwiftUI

@main
struct OpenContainerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(nil)
                .onAppear {
                    BackgroundKeeper.shared.startIfEnabled()
                }
        }
    }
}
