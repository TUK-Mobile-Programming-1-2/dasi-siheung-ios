import Foundation

extension Endpoints {
    static func conversations(page: Int = 0, size: Int = 50) -> Endpoint<Page<ConversationDTO>> {
        var query = APIQuery()
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "conversations", query: query)
    }

    static func conversation(id: Int64) -> Endpoint<ConversationDTO> {
        return Endpoint(.get, "conversations/\(id)")
    }

    static func messages(
        id: Int64,
        after: Int64? = nil,
        before: Int64? = nil,
        size: Int = 100
    ) -> Endpoint<[MessageDTO]> {
        var query = APIQuery()
        query.add("after", after)
        query.add("before", before)
        query.add("size", size)
        return Endpoint(.get, "conversations/\(id)/messages", query: query)
    }

    static func sendMessage(id: Int64, body: MessageRequest) -> Endpoint<MessageDTO> {
        return Endpoint(.post, "conversations/\(id)/messages", body: .json(body))
    }

    static func markRead(id: Int64, body: ReadRequest) -> Endpoint<ConversationDTO> {
        return Endpoint(.post, "conversations/\(id)/read", body: .json(body))
    }

    static func unreadCount() -> Endpoint<UnreadCountDTO> {
        return Endpoint(.get, "conversations/unread-count")
    }
}
