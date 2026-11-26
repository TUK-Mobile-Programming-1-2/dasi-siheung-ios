import SwiftUI

@main
struct DasiSiheungApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView(appState: appState)
                .environment(appState)
                .tint(DsColor.point)
                .onOpenURL { appState.open($0) }
        }
    }
}
