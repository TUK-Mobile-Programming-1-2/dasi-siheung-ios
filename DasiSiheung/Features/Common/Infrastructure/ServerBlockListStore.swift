import Foundation

struct CommonBlockedUser: Identifiable, Equatable, Sendable {
    let id: String
    let memberId: Int64
    let nickname: String
    let blockedAt: String
}

protocol BlockListBackendProtocol: Sendable {
    func fetchBlocksPage(page: Int, size: Int) async throws -> Page<BlockedMemberDTO>
    func block(memberId: Int64) async throws
    func unblock(memberId: Int64) async throws
    func currentScopeKey() async -> Int64?
}

struct APIClientBlockListBackend: BlockListBackendProtocol {
    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func fetchBlocksPage(page: Int, size: Int) async throws -> Page<BlockedMemberDTO> {
        try await client.send(Endpoints.blocks(page: page, size: size))
    }

    func block(memberId: Int64) async throws {
        _ = try await client.send(Endpoints.block(memberId: memberId))
    }

    func unblock(memberId: Int64) async throws {
        _ = try await client.send(Endpoints.unblock(memberId: memberId))
    }

    func currentScopeKey() async -> Int64? {
        await client.snapshot.identity?.memberID
    }
}

actor ServerBlockListStore {
    static let shared = ServerBlockListStore()

    private enum Constants {
        static let pageSize = 100
        static let maxPages = 20
    }

    private let backend: any BlockListBackendProtocol
    private let ttlSeconds: TimeInterval
    private let now: @Sendable () -> Date

    private var hasSyncedScope = false
    private var currentScope: Int64?
    private var generation: UInt64 = 0
    private var cachedIds: Set<Int64> = []
    private var refreshedAt: Date?
    private var inFlightRefresh: (scope: Int64?, generation: UInt64, task: Task<Set<Int64>, Never>)?

    init(
        backend: any BlockListBackendProtocol = APIClientBlockListBackend(),
        ttlSeconds: TimeInterval = 60,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.backend = backend
        self.ttlSeconds = ttlSeconds
        self.now = now
    }

    func blockedIds() -> Set<Int64> {
        cachedIds
    }

    func refreshIds() async -> Set<Int64> {
        let (scope, gen) = await syncScope()

        if let refreshedAt, now().timeIntervalSince(refreshedAt) < ttlSeconds {
            return cachedIds
        }

        if let inFlight = inFlightRefresh,
           inFlight.scope == scope,
           inFlight.generation == gen {
            return await inFlight.task.value
        }

        let task = Task<Set<Int64>, Never> {
            do {
                _ = try await self.loadAllPages(expectedScope: scope, expectedGeneration: gen)
            } catch {
                // Keep previous cachedIds when refresh fails; caller gets the retained IDs.
            }
            return self.currentIdsIfSame(scope: scope, generation: gen)
        }
        inFlightRefresh = (scope, gen, task)
        let result = await task.value
        if inFlightRefresh?.generation == gen && inFlightRefresh?.scope == scope {
            inFlightRefresh = nil
        }
        return result
    }

    func all() async throws -> [CommonBlockedUser] {
        let (scope, gen) = await syncScope()
        let rows = try await loadAllPages(expectedScope: scope, expectedGeneration: gen)
        return rows.map { dto in
            CommonBlockedUser(
                id: String(dto.id),
                memberId: dto.id,
                nickname: dto.name,
                blockedAt: CommonFormatters.dayLabel(dto.blockedAt ?? "")
            )
        }
    }

    func block(memberId: Int64) async throws {
        let (scope, gen) = await syncScope()
        try await backend.block(memberId: memberId)
        let afterScope = await backend.currentScopeKey()
        guard afterScope == scope, generation == gen else {
            resetCache(to: afterScope)
            return
        }
        cachedIds.insert(memberId)
    }

    func unblock(memberId: Int64) async throws {
        let (scope, gen) = await syncScope()
        try await backend.unblock(memberId: memberId)
        let afterScope = await backend.currentScopeKey()
        guard afterScope == scope, generation == gen else {
            resetCache(to: afterScope)
            return
        }
        cachedIds.remove(memberId)
    }

    func clear() {
        inFlightRefresh?.task.cancel()
        inFlightRefresh = nil
        generation &+= 1
        cachedIds.removeAll()
        refreshedAt = nil
    }

    // MARK: - Private

    private func syncScope() async -> (Int64?, UInt64) {
        let scope = await backend.currentScopeKey()
        if !hasSyncedScope {
            hasSyncedScope = true
            currentScope = scope
        } else if scope != currentScope {
            resetCache(to: scope)
        }
        return (currentScope, generation)
    }

    private func resetCache(to scope: Int64?) {
        inFlightRefresh?.task.cancel()
        inFlightRefresh = nil
        currentScope = scope
        generation &+= 1
        cachedIds.removeAll()
        refreshedAt = nil
    }

    private func currentIdsIfSame(scope: Int64?, generation expectedGeneration: UInt64) -> Set<Int64> {
        guard currentScope == scope, generation == expectedGeneration else {
            return []
        }
        return cachedIds
    }

    private func loadAllPages(expectedScope: Int64?, expectedGeneration: UInt64) async throws -> [BlockedMemberDTO] {
        var rows: [BlockedMemberDTO] = []
        var page = 0
        var hasNext = false
        repeat {
            let scopeBefore = await backend.currentScopeKey()
            guard scopeBefore == expectedScope, generation == expectedGeneration else {
                if scopeBefore != currentScope { resetCache(to: scopeBefore) }
                throw APIError.unauthorized
            }
            let res = try await backend.fetchBlocksPage(page: page, size: Constants.pageSize)
            let scopeAfter = await backend.currentScopeKey()
            guard scopeAfter == expectedScope, generation == expectedGeneration else {
                if scopeAfter != currentScope { resetCache(to: scopeAfter) }
                throw APIError.unauthorized
            }
            rows.append(contentsOf: res.content)
            hasNext = res.hasNext
            page += 1
        } while hasNext && page < Constants.maxPages

        cachedIds = Set(rows.map(\.id))
        refreshedAt = now()
        return rows
    }
}
