import Foundation
import Observation

@MainActor @Observable
final class ExploreChatModel {
    static let pageSize = 50

    let api: ExploreAPI
    let reference: ExploreChatReference
    let providerMode: Bool
    let tracksVisibility: Bool
    private let blockStore: ServerBlockListStore
    var room: ConversationDTO?
    var application: ApplicationDTO?
    var messages: [MessageDTO] = []
    var negotiable = false
    var error: String?
    private(set) var hasOlder = false
    private(set) var loadingOlder = false
    private(set) var olderFailed = false
    // A locally sent message can arrive before earlier incoming messages have been polled.
    private(set) var lastSentMessageID: Int64?
    private(set) var acknowledgedMessageID: Int64 = 0
    private var lastFetched: Int64?
    private var lastIncomingFetched: Int64?
    private var visibleIncomingID: Int64?
    private var readLocked = false
    private var readWaiters: [CheckedContinuation<Void, Never>] = []
    private var revision = 0
    func invalidatePoll() { revision += 1 }
    private var checkedApplications = false
    private var checkedSpace = false
    private var linkedApplication: Int64?

    init(
        api: ExploreAPI,
        reference: ExploreChatReference,
        providerMode: Bool = false,
        tracksVisibility: Bool = false,
        blockStore: ServerBlockListStore = .shared
    ) {
        self.api = api
        self.reference = reference
        self.providerMode = providerMode
        self.tracksVisibility = tracksVisibility
        self.blockStore = blockStore
    }

    func open() async throws {
        guard room == nil else { return }
        let result: ConversationDTO
        switch reference {
        case .space(let id): result = try await api.send(Endpoints.openConversation(spaceId: id))
        case .application(let id):
            result = try await api.send(Endpoints.openApplicationConversation(id: id))
            linkedApplication = id
        case .conversation(let id): result = try await api.send(Endpoints.conversation(id: id))
        }
        try Task.checkCancellation()
        room = result
        acknowledgedMessageID = result.myLastReadMessageId ?? 0
    }

    func refresh() async throws {
        guard let room else { return }
        let ticket = revision
        let after = lastFetched
        async let metadata = api.send(Endpoints.conversation(id: room.id))
        let endpoint = after == nil
            ? Endpoints.messages(id: room.id, after: nil, size: Self.pageSize)
            : Endpoints.messages(id: room.id, after: after)
        let received = try await api.send(endpoint)
        let fresh = try await metadata
        try Task.checkCancellation()
        guard ticket == revision else { return }
        self.room = fresh
        merge(received)
        if after == nil {
            hasOlder = received.count >= Self.pageSize
            olderFailed = false
        }
        if let latest = received.map(\.id).max() {
            lastFetched = max(lastFetched ?? 0, latest)
        }
        if let latestIncoming = received.filter({ !$0.mine }).map(\.id).max() {
            lastIncomingFetched = max(lastIncomingFetched ?? 0, latestIncoming)
        }
        acknowledgedMessageID = max(acknowledgedMessageID, fresh.myLastReadMessageId ?? 0)

        if !tracksVisibility {
            if let latestIncoming = lastIncomingFetched, latestIncoming > acknowledgedMessageID {
                _ = try await api.send(Endpoints.markRead(id: room.id, body: ReadRequest(lastMessageId: latestIncoming)))
                acknowledgedMessageID = latestIncoming
            }
        }

        if ticket == revision && !providerMode {
            if linkedApplication == nil && !checkedApplications {
                let mine = try await api.all(id: \ApplicationSummaryDTO.id) { Endpoints.myApplications(page: $0, size: $1) }
                    .filter { $0.spaceId == room.spaceId }
                checkedApplications = true
                linkedApplication = (mine.first { $0.status == "PENDING" } ?? mine.first { $0.status == "APPROVED" })?.id
            }
            if let id = linkedApplication {
                let detail = try await api.send(Endpoints.application(id: id))
                guard ticket == revision else { return }
                application = detail
            }
            if !checkedSpace {
                let space = try await api.send(Endpoints.space(id: room.spaceId))
                guard ticket == revision else { return }
                checkedSpace = true
                negotiable = space.priceNegotiable
            }
        }

        if tracksVisibility && ticket == revision {
            await acknowledgeVisibleMessages()
        }
    }

    func loadOlder(auto: Bool = false) async {
        guard let room, !loadingOlder, hasOlder else { return }
        if auto && olderFailed { return }
        guard let firstID = messages.first?.id, firstID > 0 else { return }
        let ticket = revision
        olderFailed = false
        loadingOlder = true
        error = nil
        defer { loadingOlder = false }
        do {
            let older = try await api.send(Endpoints.messages(id: room.id, before: firstID, size: Self.pageSize))
            try Task.checkCancellation()
            guard ticket == revision else { return }
            let beforeCount = messages.count
            merge(older)
            let addedCount = messages.count - beforeCount
            hasOlder = older.count >= Self.pageSize && addedCount > 0
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, ticket == revision else { return }
            olderFailed = true
            self.error = "이전 메시지를 불러오지 못했어요. 다시 시도해 주세요."
        }
    }

    func visibleMessagesChanged(lastID: Int64?) async {
        if let lastID,
           lastID > 0,
           messages.contains(where: { !$0.mine && $0.id == lastID }) {
            visibleIncomingID = lastID
        } else {
            visibleIncomingID = nil
        }
        if lastID != nil {
            await acknowledgeVisibleMessages()
        }
    }

    private func acknowledgeVisibleMessages() async {
        await withReadLock {
            guard !Task.isCancelled, let room else { return }
            let watermark = max(acknowledgedMessageID, room.myLastReadMessageId ?? 0)
            guard let id = visibleIncomingID, id > watermark else { return }
            do {
                _ = try await api.send(Endpoints.markRead(id: room.id, body: ReadRequest(lastMessageId: id)))
                acknowledgedMessageID = max(acknowledgedMessageID, id)
            } catch {
                // Keep watermark pending; next visibility sync or poll retries.
            }
        }
    }

    private func withReadLock(_ operation: () async -> Void) async {
        if readLocked {
            await withCheckedContinuation { continuation in
                readWaiters.append(continuation)
            }
        }
        readLocked = true
        defer {
            if let next = readWaiters.first {
                readWaiters.removeFirst()
                next.resume()
            } else {
                readLocked = false
            }
        }
        await operation()
    }

    func merge(_ additions: [MessageDTO]) {
        var seen = Set(messages.map(\.id))
        messages += additions.filter { seen.insert($0.id).inserted }
        messages.sort { $0.id < $1.id }
    }

    func send(_ text: String) async throws {
        guard let room, !room.blockedByMe, !text.trimmed.isEmpty, text.utf16.count <= 1000 else { return }
        let added = try await api.send(Endpoints.sendMessage(id: room.id, body: MessageRequest(content: text.trimmed)))
        merge([added])
        lastSentMessageID = added.id
    }

    func block() async throws {
        guard let id = room?.counterpart?.id else { return }
        guard await api.client.snapshot == api.owner else { throw APIError.unauthorized }
        invalidatePoll()
        try await blockStore.block(memberId: id)
        room?.blockedByMe = true
    }

    func propose(_ price: String, note: String) async throws {
        guard let application, room?.blockedByMe == false, negotiable else { throw ExploreFailure("먼저 이용 신청을 해 주세요.") }
        guard let amount = Int(price), amount > 0, price.count <= 9, note.utf16.count <= 100 else {
            throw ExploreFailure("제안 금액과 조건을 확인해 주세요")
        }
        self.application = try await api.send(
            Endpoints.offer(
                id: application.id,
                body: PriceOfferRequest(amount: amount, message: note.trimmed.isEmpty ? nil : note.trimmed)))
    }
}
