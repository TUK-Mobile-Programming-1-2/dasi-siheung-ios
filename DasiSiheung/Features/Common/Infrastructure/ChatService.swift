import Foundation

protocol ChatServiceProtocol: Sendable {
    func conversations() async throws -> [CommonConversation]
    func conversation(id: String) async throws -> CommonConversation?
    func messages(conversationId: String, after: Int64?, before: Int64?, size: Int?) async throws -> [CommonChatMessage]
    func sendMessage(conversationId: String, content: String) async throws -> CommonChatMessage
    func markRead(conversationId: String, lastMessageId: Int64) async throws
    func block(conversation: CommonConversation) async throws
}

enum ChatServiceError: Error, Equatable, Sendable {
    case invalidConversationId
    case missingCounterpart
}

struct LiveChatService: ChatServiceProtocol {
    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func conversations() async throws -> [CommonConversation] {
        let dtos = try await client.fetchAllPages(id: \.id) { page, size in
            Endpoints.conversations(page: page, size: size)
        }
        let todayYMD = CommonFormatters.seoulTodayYMD()
        return dtos.map { Self.mapConversation($0, todayYMD: todayYMD) }
    }

    func conversation(id: String) async throws -> CommonConversation? {
        guard let cid = Int64(id) else { return nil }
        do {
            let dto = try await client.send(Endpoints.conversation(id: cid))
            return Self.mapConversation(dto, todayYMD: CommonFormatters.seoulTodayYMD())
        } catch let error as APIError where error.status == 403 || error.status == 404 {
            return nil
        }
    }

    func messages(conversationId: String, after: Int64?, before: Int64?, size: Int?) async throws -> [CommonChatMessage] {
        guard let cid = Int64(conversationId) else { throw ChatServiceError.invalidConversationId }
        let dtos = try await client.send(
            Endpoints.messages(id: cid, after: after, before: before, size: size ?? 50)
        )
        return dtos.map(Self.mapMessage)
    }

    func sendMessage(conversationId: String, content: String) async throws -> CommonChatMessage {
        guard let cid = Int64(conversationId) else { throw ChatServiceError.invalidConversationId }
        let dto = try await client.send(
            Endpoints.sendMessage(id: cid, body: MessageRequest(content: content))
        )
        return Self.mapMessage(dto)
    }

    func markRead(conversationId: String, lastMessageId: Int64) async throws {
        guard let cid = Int64(conversationId) else { throw ChatServiceError.invalidConversationId }
        _ = try await client.send(
            Endpoints.markRead(id: cid, body: ReadRequest(lastMessageId: lastMessageId))
        )
    }

    func block(conversation: CommonConversation) async throws {
        guard let rawId = conversation.counterpartId, let memberId = Int64(rawId) else {
            throw ChatServiceError.missingCounterpart
        }
        try await ServerBlockListStore.shared.block(memberId: memberId)
    }

    static func mapConversation(_ dto: ConversationDTO, todayYMD: String) -> CommonConversation {
        let unreadClamped = Int(min(max(0, dto.unreadCount), Int64(Int.max)))
        return CommonConversation(
            id: String(dto.id),
            title: dto.counterpart?.name ?? dto.spaceTitle,
            lastMessage: dto.lastMessagePreview ?? "",
            time: dto.lastMessageAt.map { CommonFormatters.shortChatTime($0, todayYMD: todayYMD) } ?? "",
            unread: unreadClamped,
            counterpartRole: CommonRoleLabels.mobileRole(from: dto.counterpart?.role),
            context: dto.spaceTitle,
            counterpartPhotoURL: nil,
            counterpartId: dto.counterpart.map { String($0.id) },
            spaceId: dto.spaceId != 0 ? String(dto.spaceId) : nil,
            spaceThumbnailURL: CommonFormatters.resolveImageURL(dto.spaceThumbnailUrl),
            blocked: dto.blockedByMe,
            counterpartLastReadMessageId: dto.counterpartLastReadMessageId ?? 0
        )
    }

    static func mapMessage(_ dto: MessageDTO) -> CommonChatMessage {
        CommonChatMessage(
            id: String(dto.id),
            conversationId: String(dto.conversationId),
            senderId: dto.senderId,
            senderName: dto.senderName,
            mine: dto.mine,
            content: dto.content,
            time: CommonFormatters.clockTime(dto.createdAt ?? ""),
            date: CommonFormatters.dayLabel(dto.createdAt ?? "")
        )
    }
}
