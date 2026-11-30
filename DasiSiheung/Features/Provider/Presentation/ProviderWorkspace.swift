import SwiftUI

enum ProviderRoute: Hashable {
    case spaceInfo(Int64), review(Int64), register, reviews(Int64?), reply(Int64), chat(Int64), inbox, chatApplication(Int64)
}

@MainActor @Observable
final class ProviderModel {
    let api: ExploreAPI
    let file: ProviderDraftFile
    var activeTab: ProviderTab = .mySpace
    var mySpaceStack: [ProviderRoute] = []
    var requestsStack: [ProviderRoute] = []
    var stack: [ProviderRoute] {
        get { activeTab == .requests ? requestsStack : mySpaceStack }
        set {
            if activeTab == .requests {
                requestsStack = newValue
            } else {
                mySpaceStack = newValue
            }
        }
    }
    var hasActiveRoute: Bool { !mySpaceStack.isEmpty || !requestsStack.isEmpty }
    var submitting = false
    var step = 0
    var requestStatus = ProviderRequestStatus.pending
    var requestSpaceID: Int64?
    var spaces: [ProviderSpaceSummaryResponse] = []
    var requests: [ApplicationSummaryDTO] = []
    var heads: [Int64: Int] = [:]
    var reviewCount: Int?
    var listError: String?
    var loaded = false
    private(set) var revision = 0
    private(set) var listVersion = 0
    var toast: String?
    var toastID = UUID()
    var editingSpace: ProviderSpaceResponse?
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    init(api: ExploreAPI, memberID: Int64, draftFile: ProviderDraftFile? = nil) {
        self.api = api
        file = draftFile ?? ProviderDraftFile(memberID: memberID)
    }

    deinit { loadTask?.cancel() }

    func show(_ text: String) {
        toast = text
        toastID = UUID()
    }

    func push(_ route: ProviderRoute) {
        guard !submitting, stack.last != route else { return }
        stack.append(route)
    }

    func back() {
        guard !submitting, !stack.isEmpty else { return }
        if stack.last == .register, step > 0 { step -= 1 }
        else { stack.removeLast() }
    }

    func edit(_ space: ProviderSpaceResponse?) {
        guard !stack.contains(.register) else { return }
        editingSpace = space
        step = 0
        push(.register)
    }

    func invalidate() {
        loadTask?.cancel()
        revision += 1
    }

    func load() async {
        loadTask?.cancel()
        revision += 1
        let ticket = revision
        let api = api
        let task = Task {
            async let spacesResult = api.all(id: \ProviderSpaceSummaryResponse.id) { Endpoints.providerSpaces(page: $0, size: $1) }
            async let requestsResult = api.all(id: \ApplicationSummaryDTO.id) { Endpoints.providerApplications(page: $0, size: $1) }
            async let reviewsResult = try? api.send(Endpoints.providerReviews(replied: false, size: 1))
            do {
                let (newSpaces, newRequests) = try await (spacesResult, requestsResult)
                try Task.checkCancellation()
                guard revision == ticket else { return }
                spaces = newSpaces
                requests = newRequests
                heads = heads.filter { id, _ in newRequests.contains { $0.id == id && $0.providerStatus == .pending } }
                listVersion += 1
                loaded = true
                listError = nil
            } catch {
                guard !Task.isCancelled, revision == ticket else { return }
                listError = ProviderRules.message(error)
            }
            let badge = await reviewsResult?.totalElements
            guard !Task.isCancelled, revision == ticket else { return }
            if let badge { reviewCount = Int(clamping: badge) }
        }
        loadTask = task
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    func loadHeads() async {
        let ticket = revision
        let pending = requests.filter { $0.providerStatus == .pending && heads[$0.id] == nil }
        for start in stride(from: 0, to: pending.count, by: 4) {
            guard !Task.isCancelled, ticket == revision else { return }
            let batch = Array(pending.dropFirst(start).prefix(4).map(\.id))
            let api = api
            let updates = await withTaskGroup(of: (Int64, Int?).self) { group in
                for id in batch {
                    group.addTask { (id, try? await api.send(Endpoints.application(id: id)).headcount) }
                }
                var values: [Int64: Int] = [:]
                for await (id, headcount) in group { values[id] = headcount }
                return values
            }
            guard !Task.isCancelled, ticket == revision else { return }
            heads.merge(updates) { _, new in new }
        }
    }

    func changeStatus(_ space: ProviderSpaceSummaryResponse) async {
        guard !submitting, let status = ProviderSpaceStatus(rawValue: space.status),
              let endpoint = status.endpoint(space.id) else { return }
        submitting = true
        invalidate()
        do {
            _ = try await api.send(endpoint)
            show("공간 상태를 변경했어요")
        } catch { show(ProviderRules.message(error, mutation: true)) }
        await load()
        submitting = false
    }

    func openPending(_ id: Int64?) {
        guard !submitting, stack.isEmpty else { return }
        requestSpaceID = id
        requestStatus = .pending
    }
}

struct ProviderWorkspace<Tabs: View>: View {
    @Bindable var appState: AppState
    var client = APIClient.shared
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
                    toastState.show(toast)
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
            ProviderChatRoom(reference: .conversation(id), state: ExploreState(api: model.api, router: appState), show: model.show)
        case .inbox:
            ProviderInboxView(model: model, appState: appState)
        case .chatApplication(let appID):
            ProviderChatRoom(reference: .application(appID), state: ExploreState(api: model.api, router: appState), show: model.show)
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
    let show: (String) -> Void

    var body: some View {
        ExploreChatRoom(reference: reference, providerMode: true)
            .environment(state)
            .onChange(of: state.toastID) {
                if let toast = state.toast { show(toast) }
            }
    }
}
