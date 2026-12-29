import Foundation
import Observation

enum ProviderRoute: Hashable {
    case spaceInfo(Int64), review(Int64), register, reviews(Int64?), reply(Int64), chat(Int64), inbox, chatApplication(Int64)
    case report(CommonReportTarget), myReports, myReportDetail(String)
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
    var toastTone: DsToastTone = .success
    var toastID = UUID()
    var editingSpace: ProviderSpaceResponse?
    @ObservationIgnored let today: () -> Date
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    init(
        api: ExploreAPI,
        memberID: Int64,
        draftFile: ProviderDraftFile? = nil,
        today: @escaping () -> Date = { ExploreDate.today }
    ) {
        self.api = api
        file = draftFile ?? ProviderDraftFile(memberID: memberID)
        self.today = today
    }

    deinit { loadTask?.cancel() }

    func show(_ text: String, tone: DsToastTone = .success) {
        toast = text
        toastTone = tone
        toastID = UUID()
    }

    func makeChatExploreState(router: AppState) -> ExploreState {
        ExploreState(
            api: api,
            router: router,
            navigationPath: (
                get: { [weak self] in
                    guard let self else { return [] }
                    return self.stack.compactMap { route in
                        if case .report(let target) = route { return .report(target) }
                        return nil
                    }
                },
                set: { [weak self] routes in
                    guard let self else { return }
                    let desired = routes.compactMap { route -> CommonReportTarget? in
                        if case .report(let target) = route { return target }
                        return nil
                    }
                    if let nextTarget = desired.last,
                       !self.stack.contains(.report(nextTarget)) {
                        self.push(.report(nextTarget))
                    } else if desired.isEmpty, case .report = self.stack.last {
                        self.back()
                    }
                }
            )
        )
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
        let currentDay = today()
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
                heads = heads.filter { id, _ in newRequests.contains { $0.id == id && $0.providerStatus(today: currentDay) == .pending } }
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
        let currentDay = today()
        let pending = requests.filter { $0.providerStatus(today: currentDay) == .pending && heads[$0.id] == nil }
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
