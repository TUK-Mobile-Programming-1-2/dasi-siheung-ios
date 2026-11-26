import Foundation

/// The actor serializes Keychain writes, identity transitions and refresh ownership.
/// Token rotation keeps the same generation. Replacing a login always starts a new one.
actor APIClient {
    static let shared = APIClient()

    private let transport: HTTPTransport
    private let store: KeychainStore
    private let cleaner: AccountStateCleaner
    private var credentials: SessionCredentials?
    private var restored = false
    private var loginTicket = UUID()
    private var refreshTask: Task<Void, Error>?
    private var observers: [UUID: AsyncStream<SessionSnapshot>.Continuation] = [:]
    private(set) var snapshot = SessionSnapshot(generation: 0, identity: nil, end: nil)

    init(baseURL: URL = AppConfig.apiBaseURL, configuration: URLSessionConfiguration = .ephemeral,
         store: KeychainStore = KeychainStore(), cleaner: AccountStateCleaner = AccountStateCleaner()) {
        self.transport = HTTPTransport(baseURL: baseURL, configuration: configuration)
        self.store = store
        self.cleaner = cleaner
    }

    func sessionChanges() throws -> AsyncStream<SessionSnapshot> {
        try restore()
        let id = UUID()
        let (stream, continuation) = AsyncStream<SessionSnapshot>.makeStream()
        observers[id] = continuation
        continuation.yield(snapshot)
        continuation.onTermination = { [weak self] _ in Task { await self?.removeObserver(id) } }
        return stream
    }

    private func removeObserver(_ id: UUID) { observers.removeValue(forKey: id) }

    private func restore() throws {
        guard !restored else { return }
        let saved = try store.read()
        restored = true
        guard let saved else { return }
        transition(to: saved)
        let origin = snapshot
        Task { await verify(origin) }
    }

    private func transition(to next: SessionCredentials?, end: SessionEnd? = nil) {
        let previous = snapshot.identity
        credentials = next
        refreshTask = nil
        loginTicket = UUID()
        cleaner.transition(from: previous, to: next?.identity, reason: end)
        snapshot = SessionSnapshot(generation: snapshot.generation + 1, identity: next?.identity, end: end)
        for observer in observers.values { observer.yield(snapshot) }
    }

    @discardableResult
    func login(email: String, password: String) async throws -> SessionSnapshot {
        try restore()
        let ticket = UUID()
        loginTicket = ticket
        let response = try await transport.call(Endpoints.login(body: LoginRequest(email: email, password: password)))
        do {
            try Task.checkCancellation()
            guard loginTicket == ticket else { throw APIError.unauthorized }
            let next = try SessionCredentials(response)
            try store.save(next)
            transition(to: next)
            return snapshot
        } catch {
            revoke(response.refreshToken)
            throw error
        }
    }

    @discardableResult
    func logout(expected: SessionSnapshot? = nil) throws -> SessionSnapshot {
        try restore()
        if let expected, expected != snapshot { throw APIError.unauthorized }
        let token = credentials?.refreshToken
        try store.clear()
        transition(to: nil, end: .logout)
        if let token { revoke(token) }
        return snapshot
    }

    func withdraw(password: String) async throws {
        try restore()
        let origin = snapshot
        do {
            _ = try await send(Endpoints.withdraw(body: WithdrawRequest(password: password)))
        } catch let error as APIError where error.body?.code == "MEMBER_NOT_FOUND" {
            // The member has already been removed.
        }
        guard origin == snapshot else { throw APIError.unauthorized }
        try clearSession(.withdrawn)
    }

    private func revoke(_ refreshToken: String) {
        Task { [transport] in
            _ = try? await transport.call(Endpoints.logout(body: RefreshTokenRequest(refreshToken: refreshToken)))
        }
    }

    private func clearSession(_ end: SessionEnd) throws {
        // Even when secure storage is unavailable, stop authorizing in this process.
        defer { transition(to: nil, end: end) }
        try store.clear()
    }

    func ping() async throws -> Bool {
        _ = try await transport.call(Endpoints.ping())
        return true
    }

    func send<T>(_ endpoint: Endpoint<T>, expected: SessionSnapshot? = nil) async throws -> T {
        try restore()
        let origin = snapshot
        if let expected, origin != expected { throw APIError.unauthorized }
        let session = endpoint.access == .anonymous ? nil : credentials
        if session == nil && endpoint.access == .authenticated { throw APIError.unauthorized }
        do {
            let result = try await transport.call(endpoint, authorization: session?.authorization)
            guard origin == snapshot else { throw APIError.unauthorized }
            return result
        } catch {
            guard origin == snapshot else { throw APIError.unauthorized }
            guard let failure = error as? APIError, failure.status == 401, let session else { throw error }
            if endpoint.method != .get {
                Task { await verify(origin) }
                throw failure
            }
            try await refresh(session, origin: origin)
            try Task.checkCancellation()
            guard origin == snapshot, let credentials else { throw APIError.unauthorized }
            do {
                let result = try await transport.call(endpoint, authorization: credentials.authorization)
                guard origin == snapshot else { throw APIError.unauthorized }
                return result
            } catch {
                guard origin == snapshot else { throw APIError.unauthorized }
                throw error
            }
        }
    }

    private func refresh(_ rejected: SessionCredentials, origin: SessionSnapshot) async throws {
        guard origin == snapshot, let current = credentials else { throw APIError.unauthorized }
        guard rejected.refreshToken == current.refreshToken && rejected.accessToken == current.accessToken else { return }
        if let refreshTask { return try await refreshTask.value }
        let task = Task { try await rotate(current, origin: origin) }
        refreshTask = task
        try await task.value
    }

    private func rotate(_ current: SessionCredentials, origin: SessionSnapshot) async throws {
        defer { if snapshot == origin { refreshTask = nil } }
        guard snapshot == origin else { throw APIError.unauthorized }
        do {
            let dto = try await transport.call(Endpoints.refresh(body: RefreshTokenRequest(refreshToken: current.refreshToken)))
            do {
                guard snapshot == origin else { throw APIError.unauthorized }
                let next = try SessionCredentials(dto)
                guard next.identity == current.identity else { throw APIError(kind: .invalidResponse) }
                try store.save(next)
                credentials = next
            } catch {
                revoke(dto.refreshToken)
                throw error
            }
        } catch {
            guard snapshot == origin else { throw APIError.unauthorized }
            if let failure = error as? APIError {
                if failure.status == 401 || failure.status == 403 || failure.kind == .invalidResponse || failure.body?.code == "UNSUPPORTED_ACCOUNT" {
                    try clearSession(.expired)
                }
            } else {
                // Rotation already invalidated the old refresh token and persistence failed.
                try clearSession(.expired)
            }
            throw error
        }
    }

    private func verify(_ origin: SessionSnapshot) async {
        guard snapshot == origin, let identity = origin.identity else { return }
        do {
            let profile = try await send(Endpoints.me())
            guard snapshot == origin else { return }
            if profile.id != identity.memberID || profile.role != identity.role.signupRole.rawValue || profile.status != "ACTIVE" {
                try clearSession(.expired)
            }
        } catch let error as APIError where error.body?.code == "MEMBER_NOT_FOUND" && origin == snapshot {
            try? clearSession(.expired)
        } catch {
            // Offline verification leaves the locally restored session usable.
        }
    }

    func fetchAllPages<Item, ID: Hashable>(id: KeyPath<Item, ID>, expected: SessionSnapshot? = nil,
                                           endpoint: (Int, Int) -> Endpoint<Page<Item>>) async throws -> [Item] {
        try restore()
        let origin = snapshot
        if let expected, expected != origin { throw APIError.unauthorized }
        var seen = Set<ID>()
        var result: [Item] = []
        for page in 0..<200 {
            let request = endpoint(page, 100)
            guard request.method == .get else { throw APIError(kind: .invalidResponse) }
            var attempt = 1
            while true {
                try Task.checkCancellation()
                guard origin == snapshot else { throw APIError.unauthorized }
                do {
                    let next = try await send(request)
                    guard origin == snapshot else { throw APIError.unauthorized }
                    let count = result.count
                    for item in next.content where seen.insert(item[keyPath: id]).inserted { result.append(item) }
                    if !next.hasNext || result.count == count { return result }
                    break
                } catch let error as APIError {
                    let transient = error.kind == .network || error.status == 408 || (500...599).contains(error.status ?? 0)
                    guard transient && attempt < 3 else { throw error }
                    try await Task.sleep(for: .milliseconds(400 * attempt))
                    attempt += 1
                }
            }
        }
        throw APIError(kind: .invalidResponse)
    }
}
