import Foundation
import Observation

extension Array where Element == CommonConversation {
    func filtered(by filter: CommonChatFilter) -> [CommonConversation] {
        switch filter {
        case .all:
            return self
        case .provider:
            return self.filter { $0.counterpartRole == .provider }
        case .creator:
            return self.filter { $0.counterpartRole == .creator }
        }
    }

    func matching(_ query: String) -> [CommonConversation] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return self }
        return filter {
            $0.title.localizedCaseInsensitiveContains(trimmed)
                || $0.context.localizedCaseInsensitiveContains(trimmed)
                || $0.lastMessage.localizedCaseInsensitiveContains(trimmed)
        }
    }
}

@MainActor
@Observable
final class ChatListViewModel {
    static let pollIntervalSeconds: UInt64 = 5

    let role: AccountRole?
    private let service: any ChatServiceProtocol

    private(set) var state: CommonLoadState<[CommonConversation]> = .pending
    var filter: CommonChatFilter = .all

    private var generation: UInt64 = 0
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var skeletonTask: Task<Void, Never>?

    init(
        role: AccountRole?,
        service: any ChatServiceProtocol = AppServices.chat,
        autoLoad: Bool = true
    ) {
        self.role = role
        self.service = service
        if autoLoad {
            reload()
        }
    }

    deinit {
        loadTask?.cancel()
        skeletonTask?.cancel()
    }

    func setFilter(_ newFilter: CommonChatFilter) {
        filter = newFilter
    }

    func reload() {
        loadTask?.cancel()
        skeletonTask?.cancel()
        generation &+= 1
        let mine = generation
        state = .pending
        skeletonTask = CommonSkeletonTimer.schedule { [weak self] in
            guard let self, self.generation == mine, case .pending = self.state else { return }
            self.state = .skeleton
        }
        loadTask = Task { [weak self] in
            await self?.performLoad(generation: mine)
        }
    }

    func waitForLoad() async {
        await loadTask?.value
    }

    /// 화면 깜빡임 없이 목록만 새로 맞춘다. Pending·Skeleton 진행 중에는 중복 요청하지 않고, 실패 시 기존 목록을 유지한다.
    func refreshQuietly() async {
        guard !state.isPendingOrSkeleton else { return }
        let mine = generation
        do {
            let list = try await service.conversations()
            guard !Task.isCancelled, mine == generation else { return }
            state = .loaded(list)
        } catch {
            // Keep existing loaded list when quiet poll fails or is cancelled.
        }
    }

    private func performLoad(generation mine: UInt64) async {
        defer {
            if generation == mine {
                skeletonTask?.cancel()
            }
        }
        do {
            let list = try await service.conversations()
            guard !Task.isCancelled, mine == generation else { return }
            state = .loaded(list)
        } catch is CancellationError {
            return
        } catch {
            guard mine == generation else { return }
            state = .failed
        }
    }
}

@MainActor
@Observable
final class ChatRoomViewModel {
    static let pageSize = 50
    static let pollIntervalSeconds: UInt64 = 5
    static let maxInputLength = 1000

    let conversationId: String
    let role: AccountRole?
    private let service: any ChatServiceProtocol

    private(set) var conversation: CommonConversation?
    private(set) var messages: CommonLoadState<[CommonChatMessage]> = .pending
    var input: String = ""
    private(set) var sending: Bool = false
    var error: String?

    private(set) var loadingOlder: Bool = false
    private(set) var hasOlder: Bool = false
    private(set) var olderFailed: Bool = false

    private var visibleMessageId: Int64?
    private(set) var acknowledgedMessageId: Int64 = 0
    private var readLocked = false
    private var readWaiters: [CheckedContinuation<Void, Never>] = []

    private var lastFetchedMessageID: Int64?
    private(set) var lastSentMessageID: String?
    private var messagesGeneration: UInt64 = 0
    @ObservationIgnored private var initialTask: Task<Void, Never>?
    @ObservationIgnored private var messagesTask: Task<Void, Never>?
    @ObservationIgnored private var skeletonTask: Task<Void, Never>?

    init(
        conversationId: String,
        role: AccountRole? = nil,
        service: any ChatServiceProtocol = AppServices.chat,
        autoLoad: Bool = true
    ) {
        self.conversationId = conversationId
        self.role = role
        self.service = service
        if autoLoad {
            reloadAll()
        }
    }

    deinit {
        initialTask?.cancel()
        messagesTask?.cancel()
        skeletonTask?.cancel()
    }

    func reloadAll() {
        initialTask?.cancel()
        loadMessages()
        initialTask = Task { [weak self] in
            await self?.loadConversation()
        }
    }

    func waitForInitialLoad() async {
        await initialTask?.value
        await messagesTask?.value
    }

    func loadConversation() async {
        guard !conversationId.isEmpty else { return }
        await refreshConversation()
        await acknowledgeVisibleMessages()
    }

    func loadMessages() {
        guard !conversationId.isEmpty else { return }
        messagesTask?.cancel()
        skeletonTask?.cancel()
        olderFailed = false
        lastFetchedMessageID = nil
        messagesGeneration &+= 1
        let mine = messagesGeneration
        messages = .pending
        skeletonTask = CommonSkeletonTimer.schedule { [weak self] in
            guard let self, self.messagesGeneration == mine, case .pending = self.messages else { return }
            self.messages = .skeleton
        }
        messagesTask = Task { [weak self] in
            await self?.performLoadMessages(generation: mine)
        }
    }

    func waitForMessagesLoad() async {
        await messagesTask?.value
    }

    private func performLoadMessages(generation mine: UInt64) async {
        defer {
            if messagesGeneration == mine {
                skeletonTask?.cancel()
            }
        }
        do {
            let list = try await service.messages(
                conversationId: conversationId,
                after: nil,
                before: nil,
                size: Self.pageSize
            )
            guard !Task.isCancelled, mine == messagesGeneration else { return }
            hasOlder = list.count >= Self.pageSize
            lastFetchedMessageID = list.compactMap { Int64($0.id) }.max()
            if messages.dataOrNil == nil {
                messages = .loaded(list)
            } else {
                mergeMessages(list)
            }
        } catch is CancellationError {
            return
        } catch {
            guard mine == messagesGeneration else { return }
            messages = .failed
        }
    }

    func loadOlder(auto: Bool = false) async {
        guard !conversationId.isEmpty, !loadingOlder, hasOlder else { return }
        if auto && olderFailed { return }
        guard let firstIdString = messages.dataOrNil?.first?.id,
              let firstId = Int64(firstIdString),
              firstId > 0 else {
            return
        }

        let generation = messagesGeneration
        olderFailed = false
        loadingOlder = true
        defer { loadingOlder = false }

        do {
            let older = try await service.messages(
                conversationId: conversationId,
                after: nil,
                before: firstId,
                size: Self.pageSize
            )
            guard !Task.isCancelled, generation == messagesGeneration else { return }
            let current = messages.dataOrNil ?? []
            let known = Set(current.map(\.id))
            let fresh = older.filter { !known.contains($0.id) }
            if !current.isEmpty || !fresh.isEmpty {
                messages = .loaded(fresh + current)
            }
            hasOlder = older.count >= Self.pageSize && !fresh.isEmpty
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, generation == messagesGeneration else { return }
            olderFailed = true
            self.error = "이전 메시지를 불러오지 못했어요. 다시 시도해 주세요."
        }
    }

    func pollNewMessages() async {
        guard !conversationId.isEmpty else { return }
        await refreshConversation()
        guard !Task.isCancelled, messages.dataOrNil != nil else { return }
        let generation = messagesGeneration
        do {
            let fresh = try await service.messages(
                conversationId: conversationId,
                after: lastFetchedMessageID,
                before: nil,
                size: nil
            )
            guard !Task.isCancelled, generation == messagesGeneration else { return }
            if let latest = fresh.compactMap({ Int64($0.id) }).max() {
                lastFetchedMessageID = max(lastFetchedMessageID ?? 0, latest)
            }
            mergeMessages(fresh)
        } catch is CancellationError {
            return
        } catch {
            // Keep existing messages; next 5s poll retries.
        }
        await acknowledgeVisibleMessages()
    }

    private func mergeMessages(_ fresh: [CommonChatMessage]) {
        let current = messages.dataOrNil ?? []
        var known = Set(current.map(\.id))
        let added = fresh.filter { known.insert($0.id).inserted }
        guard !added.isEmpty else { return }
        messages = .loaded((current + added).sorted { lhs, rhs in
            switch (Int64(lhs.id), Int64(rhs.id)) {
            case let (left?, right?): left < right
            case (nil, nil): lhs.id < rhs.id
            case (nil, _): false
            default: true
            }
        })
    }

    private func refreshConversation() async {
        let before = conversation
        do {
            guard let fresh = try await service.conversation(id: conversationId) else { return }
            acknowledgedMessageId = max(acknowledgedMessageId, fresh.myLastReadMessageId)
            if conversation == before {
                conversation = fresh
            }
        } catch {
            // Keep current conversation metadata on transient failure.
        }
    }

    func onInput(_ value: String) {
        input = String(value.prefix(Self.maxInputLength))
    }

    func consumeError() {
        error = nil
    }

    func send() async {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              !sending,
              !conversationId.isEmpty,
              conversation?.blocked != true else {
            return
        }
        input = ""
        sending = true
        defer { sending = false }

        do {
            let msg = try await service.sendMessage(conversationId: conversationId, content: text)
            mergeMessages([msg])
            lastSentMessageID = msg.id
        } catch is CancellationError {
            if input.isEmpty { input = text }
        } catch {
            if input.isEmpty { input = text }
            self.error = Self.blockedMemberMessage(error) ?? "메시지를 보내지 못했어요. 잠시 뒤 다시 시도해 주세요."
        }
    }

    func block(onBlocked: @escaping () -> Void) async {
        guard var current = conversation else { return }
        do {
            try await service.block(conversation: current)
            current.blocked = true
            conversation = current
            input = ""
            onBlocked()
        } catch is CancellationError {
            return
        } catch {
            self.error = "차단하지 못했어요. 잠시 뒤 다시 시도해 주세요."
        }
    }

    /// Called by the active room with the highest visible numeric message ID; nil when room is hidden.
    func visibleMessagesChanged(lastId: Int64?) async {
        if let lastId,
           lastId > 0,
           let loaded = messages.dataOrNil,
           loaded.contains(where: { !$0.mine && Int64($0.id) == lastId }) {
            visibleMessageId = lastId
        } else {
            visibleMessageId = nil
        }
        if lastId != nil {
            await acknowledgeVisibleMessages()
        }
    }

    private func acknowledgeVisibleMessages() async {
        await withReadLock {
            guard !Task.isCancelled, let conversation else { return }
            let watermark = max(acknowledgedMessageId, conversation.myLastReadMessageId)
            guard let id = visibleMessageId,
                  id > watermark,
                  !conversationId.isEmpty else {
                return
            }
            do {
                try await service.markRead(conversationId: conversationId, lastMessageId: id)
                acknowledgedMessageId = max(acknowledgedMessageId, id)
            } catch {
                // Keep watermark pending; never mark unconfirmed IDs.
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

    static func blockedMemberMessage(_ error: Error) -> String? {
        guard let apiError = error as? APIError,
              apiError.body?.code == "BLOCKED_MEMBER",
              let msg = apiError.body?.message?.trimmingCharacters(in: .whitespacesAndNewlines),
              !msg.isEmpty else {
            return nil
        }
        return msg
    }
}
