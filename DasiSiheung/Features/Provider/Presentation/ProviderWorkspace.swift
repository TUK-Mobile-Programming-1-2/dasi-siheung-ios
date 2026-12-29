import SwiftUI

struct ProviderWorkspace<Tabs: View>: View {
    @Bindable var appState: AppState
    var client = AppServices.apiClient
    let tabs: (ProviderModel, Binding<ProviderTab>) -> Tabs

    var body: some View {
        if let owner = appState.session, let identity = owner.identity, identity.role == .provider {
            ProviderWorkspaceBody(
                model: ProviderModel(api: ExploreAPI(client: client, owner: owner), memberID: identity.memberID),
                appState: appState, tabs: tabs
            ).id(owner.generation)
        }
    }
}

private struct ProviderWorkspaceBody<Tabs: View>: View {
    @State var model: ProviderModel
    @Bindable var appState: AppState
    let tabs: (ProviderModel, Binding<ProviderTab>) -> Tabs
    @State private var toastState = DsToastState()

    private var selection: Binding<ProviderTab> {
        Binding {
            appState.providerTab
        } set: { tab in
            guard !model.submitting, !model.hasActiveRoute else { return }
            if tab != appState.providerTab, tab == .requests { model.requestSpaceID = nil }
            model.activeTab = tab
            appState.providerTab = tab
        }
    }

    var body: some View {
        tabs(model, selection)
            .onAppear { model.activeTab = appState.providerTab }
            .onChange(of: appState.providerTab) { _, tab in
                if model.activeTab != tab { model.activeTab = tab }
            }
            .tint(DsColor.text)
            .overlay(alignment: .bottom) {
                DsToastHost(state: toastState, bottomPadding: model.hasActiveRoute ? 16 : 64)
                    .allowsHitTesting(false)
            }
            .onChange(of: model.toastID) { _, _ in
                if let toast = model.toast {
                    toastState.show(toast, tone: model.toastTone)
                }
            }
    }
}

private struct ProviderDestinationsModifier: ViewModifier {
    let model: ProviderModel
    let appState: AppState

    func body(content: Content) -> some View {
        content
            .navigationDestination(for: ProviderRoute.self) { route in
                destination(route)
                    .toolbar(.visible, for: .navigationBar)
                    .toolbar(.hidden, for: .tabBar)
                    .navigationBarBackButtonHidden(route == .register || model.submitting)
                    .toolbar {
                        if route != .register && model.submitting {
                            ToolbarItem(placement: .topBarLeading) {
                                Button { model.back() } label: { Label("뒤로", systemImage: "chevron.backward") }
                                    .disabled(true)
                            }
                        }
                    }
            }
    }

    @ViewBuilder private func destination(_ route: ProviderRoute) -> some View {
        switch route {
        case .spaceInfo(let id): ProviderSpaceInfoView(model: model, id: id)
        case .review(let id): ProviderRequestReviewView(model: model, id: id)
        case .register: ProviderRegisterView(model: model)
        case .reviews(let id): ProviderReviewsView(model: model, spaceID: id)
        case .reply(let id): ProviderReplyView(model: model, id: id)
        case .chat(let id):
            ProviderChatRoom(reference: .conversation(id), state: model.makeChatExploreState(router: appState), show: model.show)
        case .inbox:
            ProviderInboxView(model: model, appState: appState)
        case .chatApplication(let appID):
            ProviderChatRoom(reference: .application(appID), state: model.makeChatExploreState(router: appState), show: model.show)
        case .report(let target):
            ReportView(
                target: target,
                onBack: { model.back() },
                onMyReports: {
                    model.back()
                    model.push(.myReports)
                }
            )
        case .myReports:
            MyReportsView(
                onBack: { model.back() },
                onOpenDetail: { id in model.push(.myReportDetail(id)) }
            )
        case .myReportDetail(let id):
            MyReportDetailView(
                reportId: id,
                onBack: { model.back() }
            )
        }
    }
}

extension View {
    func providerDestinations(model: ProviderModel, appState: AppState) -> some View {
        modifier(ProviderDestinationsModifier(model: model, appState: appState))
    }
}

private struct ProviderInboxView: View {
    let model: ProviderModel
    let appState: AppState
    @State private var explore: ExploreState

    init(model: ProviderModel, appState: AppState) {
        self.model = model
        self.appState = appState
        self._explore = State(initialValue: ExploreState(api: model.api, router: appState))
    }

    var body: some View {
        ExploreInbox { item in
            if item.type == "CHAT_MESSAGE" {
                if let appID = item.applicationId {
                    model.push(.chatApplication(appID))
                } else if !model.stack.isEmpty {
                    model.stack.removeLast()
                }
            } else if let appID = item.applicationId {
                model.push(.review(appID))
            } else if !model.stack.isEmpty {
                model.stack.removeLast()
            }
        }
        .environment(explore)
    }
}

private struct ProviderChatRoom: View {
    let reference: ExploreChatReference
    @State var state: ExploreState
    let show: (String, DsToastTone) -> Void

    var body: some View {
        ExploreChatRoom(reference: reference, providerMode: true)
            .environment(state)
            .onChange(of: state.toastID) {
                if let toast = state.toast { show(toast, state.toastTone) }
            }
    }
}
