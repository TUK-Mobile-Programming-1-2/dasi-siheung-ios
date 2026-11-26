import SwiftUI

struct RootView: View {
    @Bindable var appState: AppState

    var body: some View {
        Group {
            switch appState.selectedRole {
            case nil:
                RoleSelectionView { role in
                    appState.selectRole(role)
                }
            case .creator:
                CreatorMainView(appState: appState)
            case .provider:
                ProviderMainView(appState: appState)
            }
        }
        .background(DsColor.bg.ignoresSafeArea())
    }
}

private struct CreatorMainView: View {
    @Bindable var appState: AppState

    var body: some View {
        TabView(selection: $appState.creatorTab) {
            CreatorHomeView()
                .tabItem { Label(CreatorTab.home.title, systemImage: CreatorTab.home.systemImage) }
                .tag(CreatorTab.home)

            CommunityFeedView()
                .tabItem { Label(CreatorTab.community.title, systemImage: CreatorTab.community.systemImage) }
                .tag(CreatorTab.community)

            ChatListView(role: .creator)
                .tabItem { Label(CreatorTab.chat.title, systemImage: CreatorTab.chat.systemImage) }
                .tag(CreatorTab.chat)

            MyActivityView()
                .tabItem { Label(CreatorTab.activity.title, systemImage: CreatorTab.activity.systemImage) }
                .tag(CreatorTab.activity)

            MyPageView(role: .creator) {
                appState.switchRole()
            }
            .tabItem { Label(CreatorTab.my.title, systemImage: CreatorTab.my.systemImage) }
            .tag(CreatorTab.my)
        }
    }
}

private struct ProviderMainView: View {
    @Bindable var appState: AppState

    var body: some View {
        ProviderWorkspace(appState: appState) { model, selection in
            TabView(selection: selection) {
                ProviderSpacesView(model: model) { id in
                    model.openPending(id)
                    appState.providerTab = .requests
                }
                    .tabItem { Label(ProviderTab.mySpace.title, systemImage: ProviderTab.mySpace.systemImage) }
                    .tag(ProviderTab.mySpace)

                ReceivedRequestsView(model: model)
                    .tabItem { Label(ProviderTab.requests.title, systemImage: ProviderTab.requests.systemImage) }
                    .tag(ProviderTab.requests)

                ChatListView(role: .provider)
                    .tabItem { Label(ProviderTab.chat.title, systemImage: ProviderTab.chat.systemImage) }
                    .tag(ProviderTab.chat)

                MyPageView(role: .provider) {
                    appState.switchRole()
                }
                .tabItem { Label(ProviderTab.my.title, systemImage: ProviderTab.my.systemImage) }
                .tag(ProviderTab.my)
            }
        }
    }
}
