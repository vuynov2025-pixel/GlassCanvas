import SwiftUI

@main
struct GlassCanvasApp: App {
    var body: some Scene {
        WindowGroup {
            RootTabs()
        }
    }
}

struct RootTabs: View {
    @StateObject private var store = CanvasStore()

    var body: some View {
        TabView {
            CanvasView(store: store)
                .tag("home")
                .tabItem { Label("Главная", systemImage: "square.on.circle") }

            SettingsScreen(store: store)
                .tag("settings")
                .tabItem { Label("Настройки", systemImage: "gearshape.fill") }
        }
        .tint(.cyan)
        .preferredColorScheme(.dark)
    }
}
