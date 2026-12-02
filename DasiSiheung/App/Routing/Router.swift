import Foundation
import Observation

enum AuthDestination: Equatable {
    case emailLogin, signupRole, signupTerms(AccountRole), signupAccount(AccountRole), signupComplete
}

enum AppRoot: Equatable {
    case splash, startupError, auth(AuthDestination), creator(SessionIdentity), provider(SessionIdentity)
}

enum CreatorRoute: Hashable {
    case search
    case list
    case map
    case mapFocus(Int64)
    case inbox
    case spaceDetail(Int64)
    case spaceReviews(Int64, title: String)
    case apply(Int64)
    case application(Int64)
    case chat(ExploreChatReference)
    case writeReview(applicationID: String)
    case photoRecord(applicationID: String, spaceName: String, period: String)
    case report(CommonReportTarget)
    case myReports
    case myReportDetail(String)
}

struct ExploreSimilarSeed: Equatable, Sendable {
    let id = UUID()
    let regions: [ExploreRegion]
    let activity: ExploreActivity
}
enum RoutingNotice: Equatable {
    case expired, withdrawn, providerSpaceLink

    var message: String {
        switch self {
        case .expired: return "로그인이 만료되었어요. 다시 로그인해 주세요"
        case .withdrawn: return "탈퇴가 완료됐어요. 개인정보는 삭제되었고 이 계정으로는 다시 로그인할 수 없어요"
        case .providerSpaceLink: return "이용자 계정으로 전환한 뒤 공간 링크를 다시 열어 주세요."
        }
    }
}

@MainActor @Observable
final class AppState {
    private let api: APIClient
    private let defaults: UserDefaults
    private let now: () -> ContinuousClock.Instant
    @ObservationIgnored private var observer: Task<Void, Never>?
    @ObservationIgnored private var pendingSpace: (id: Int64, deadline: ContinuousClock.Instant)?
    private(set) var session: SessionSnapshot?

    private(set) var root: AppRoot = .splash
    private(set) var notice: RoutingNotice?
    private(set) var signupRole: AccountRole
    var creatorTab = CreatorTab.home
    var providerTab = ProviderTab.mySpace
    var homePath: [CreatorRoute] = []
    var pendingSimilarSeed: ExploreSimilarSeed?
    var selectedRole: AccountRole? { session?.identity?.role }

    init(api: APIClient = .shared, defaults: UserDefaults = .standard,
         now: @escaping () -> ContinuousClock.Instant = { .now }, startImmediately: Bool = true) {
        self.api = api
        self.defaults = defaults
        self.now = now
        signupRole = defaults.string(forKey: "signupRoleHint").flatMap(AccountRole.init(rawValue:)) ?? .creator
        if startImmediately { start() }
    }

    deinit { observer?.cancel() }

    func start() {
        observer?.cancel()
        root = .splash
        let started = ContinuousClock.now
        observer = Task { [weak self, api] in
            let timeout = Task { [weak self] in
                try await Task.sleep(for: .seconds(3))
                if self?.root == .splash { self?.root = .startupError }
            }
            defer { timeout.cancel() }
            do {
                let changes = try await api.sessionChanges()
                timeout.cancel()
                try await Task.sleep(until: started.advanced(by: .seconds(2)), clock: .continuous)
                guard self?.root == .splash else { return }
                self?.apply(await api.snapshot)
                for await snapshot in changes {
                    if Task.isCancelled { return }
                    self?.apply(snapshot)
                }
            } catch {
                if !Task.isCancelled { self?.root = .startupError }
            }
        }
    }

    func apply(_ next: SessionSnapshot) {
        if let session, next.generation < session.generation { return }
        guard root == .splash || next != session else { return }
        let previous = session
        session = next
        creatorTab = .home
        providerTab = .mySpace
        homePath.removeAll()
        notice = nil
        if previous?.identity != nil { pendingSpace = nil }
        if let identity = next.identity {
            root = identity.role == .creator ? .creator(identity) : .provider(identity)
        } else {
            root = .auth(.emailLogin)
            if next.end == .expired { notice = .expired }
            if next.end == .withdrawn { notice = .withdrawn }
        }
        consumeSpaceLink()
    }

    func beginSignup() {
        guard root == .auth(.emailLogin) else { return }
        notice = nil
        root = .auth(.signupRole)
    }

    func selectRole(_ role: AccountRole) {
        guard root == .auth(.signupRole) else { return }
        remember(role)
        root = .auth(.signupTerms(role))
    }

    func reselectSignupRole() {
        guard case .auth(.signupTerms) = root else { return }
        root = .auth(.signupRole)
    }

    func acceptTerms() {
        guard case .auth(.signupTerms(let role)) = root else { return }
        root = .auth(.signupAccount(role))
    }

    func signup(email: String, password: String, name: String, phone: String, phoneVerificationToken: String) async throws {
        guard case .auth(.signupAccount(let role)) = root else { return }
        let body = SignupRequest(
            email: email,
            password: password,
            name: name,
            phone: phone,
            phoneVerificationToken: phoneVerificationToken,
            role: role.signupRole
        )
        _ = try await api.send(Endpoints.signup(body: body))
        if root == .auth(.signupAccount(role)) { root = .auth(.signupComplete) }
    }

    func returnToLogin() {
        guard case .auth = root else { return }
        root = .auth(.emailLogin)
    }

    func login(email: String, password: String) async throws {
        guard root == .auth(.emailLogin) else { return }
        apply(try await api.login(email: email, password: password))
    }

    func logout(switchAccount: Bool = false) async throws {
        guard let session, let role = session.identity?.role else { return }
        let cleared = try await api.logout(expected: session)
        if switchAccount { remember(role == .creator ? .provider : .creator) }
        apply(cleared)
    }

    // Compatibility with the original host's synchronous menu action.
    func switchRole() { Task { try? await logout(switchAccount: true) } }

    private func remember(_ role: AccountRole) {
        signupRole = role
        defaults.set(role.rawValue, forKey: "signupRoleHint")
    }

    func dismissNotice() { notice = nil }

    @discardableResult
    func open(_ url: URL) -> Bool {
        guard let id = Self.sharedSpaceID(url) else { return false }
        pendingSpace = (id, now().advanced(by: .seconds(600)))
        consumeSpaceLink()
        return true
    }

    private func consumeSpaceLink() {
        guard let role = selectedRole, let pendingSpace else { return }
        self.pendingSpace = nil
        guard now() < pendingSpace.deadline else { return }
        if role == .provider {
            notice = .providerSpaceLink
        } else {
            creatorTab = .home
            homePath = [.spaceDetail(pendingSpace.id)]
        }
    }

    static func sharedSpaceID(_ url: URL) -> Int64? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "dasi-siheung", parts.percentEncodedHost == "space",
              parts.user == nil, parts.password == nil, parts.port == nil else { return nil }
        var path = parts.percentEncodedPath[...]
        guard path.first == "/" else { return nil }
        path.removeFirst()
        if path.last == "/" { path.removeLast() }
        guard (1...19).contains(path.utf8.count), path.first != "0",
              path.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return Int64(path)
    }
}
