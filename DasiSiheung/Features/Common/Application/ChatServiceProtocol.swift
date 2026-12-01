import Foundation

protocol ChatServiceProtocol: Sendable {
    func conversations() async throws -> [CommonConversation]
    func conversation(id: String) async throws -> CommonConversation?
    func messages(conversationId: String, after: Int64?, before: Int64?, size: Int?) async throws -> [CommonChatMessage]
    func sendMessage(conversationId: String, content: String) async throws -> CommonChatMessage
    func markRead(conversationId: String, lastMessageId: Int64) async throws
    func block(conversation: CommonConversation) async throws
}
