import Foundation

struct MessageRequest: Codable, Sendable {
    var content: String
}

struct ReadRequest: Codable, Sendable {
    var lastMessageId: Int64
}

struct ConversationDTO: Codable, Sendable {
    var id: Int64
    var spaceId: Int64 = 0
    var spaceTitle: String = ""
    var spaceThumbnailUrl: String?
    var counterpart: CounterpartDTO?
    var lastMessagePreview: String?
    var lastMessageAt: String?
    var unreadCount: Int64 = 0
    var myLastReadMessageId: Int64?
    var counterpartLastReadMessageId: Int64?
    var blockedByMe: Bool = false
}

extension ConversationDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        spaceId = try values.decodeIfPresent(Int64.self, forKey: .spaceId) ?? 0
        spaceTitle = try values.decodeIfPresent(String.self, forKey: .spaceTitle) ?? ""
        spaceThumbnailUrl = try values.decodeIfPresent(String.self, forKey: .spaceThumbnailUrl)
        counterpart = try values.decodeIfPresent(CounterpartDTO.self, forKey: .counterpart)
        lastMessagePreview = try values.decodeIfPresent(String.self, forKey: .lastMessagePreview)
        lastMessageAt = try values.decodeIfPresent(String.self, forKey: .lastMessageAt)
        unreadCount = try values.decodeIfPresent(Int64.self, forKey: .unreadCount) ?? 0
        myLastReadMessageId = try values.decodeIfPresent(Int64.self, forKey: .myLastReadMessageId)
        counterpartLastReadMessageId = try values.decodeIfPresent(Int64.self, forKey: .counterpartLastReadMessageId)
        blockedByMe = try values.decodeIfPresent(Bool.self, forKey: .blockedByMe) ?? false
    }
}

struct CounterpartDTO: Codable, Sendable {
    var id: Int64
    var name: String = ""
    var role: String = "PROVIDER"
}

extension CounterpartDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        role = try values.decodeIfPresent(String.self, forKey: .role) ?? "PROVIDER"
    }
}

struct MessageDTO: Codable, Sendable {
    var id: Int64
    var conversationId: Int64 = 0
    var senderId: Int64 = 0
    var senderName: String = ""
    var mine: Bool = false
    var content: String = ""
    var createdAt: String?
}

extension MessageDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        conversationId = try values.decodeIfPresent(Int64.self, forKey: .conversationId) ?? 0
        senderId = try values.decodeIfPresent(Int64.self, forKey: .senderId) ?? 0
        senderName = try values.decodeIfPresent(String.self, forKey: .senderName) ?? ""
        mine = try values.decodeIfPresent(Bool.self, forKey: .mine) ?? false
        content = try values.decodeIfPresent(String.self, forKey: .content) ?? ""
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

struct UnreadCountDTO: Codable, Sendable {
    var count: Int64 = 0
}

extension UnreadCountDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        count = try values.decodeIfPresent(Int64.self, forKey: .count) ?? 0
    }
}
