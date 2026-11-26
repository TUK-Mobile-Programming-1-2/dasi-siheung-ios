import SwiftUI

@main
struct DasiSiheungApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView(appState: appState)
                .tint(DsColor.point)
        }
    }
}

@MainActor
@Observable
final class AppState {
    var selectedRole: AccountRole?
    var creatorTab: CreatorTab = .home
    var providerTab: ProviderTab = .mySpace

    func selectRole(_ role: AccountRole) {
        selectedRole = role
    }

    func switchRole() {
        selectedRole = nil
    }
}
