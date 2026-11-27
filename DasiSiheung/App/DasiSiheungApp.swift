import SwiftUI

@main
struct DasiSiheungApp: App {
    @State private var appState = AppState()
    @State private var themeStore = ThemeModeStore.shared

    var body: some Scene {
        WindowGroup {
            RootView(appState: appState)
                .environment(appState)
                .preferredColorScheme(themeStore.mode.colorScheme)
                .onOpenURL { appState.open($0) }
        }
    }
}
