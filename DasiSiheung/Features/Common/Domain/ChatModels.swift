import Foundation

enum CommonChatFilter: String, CaseIterable, Identifiable, Sendable {
    case all = "ALL"
    case provider = "PROVIDER"
    case creator = "CREATOR"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "전체"
        case .provider: return "제공자"
        case .creator: return "창작자"
        }
    }
}

struct CommonConversation: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let title: String
    let lastMessage: String
    let time: String
    let unread: Int
    let counterpartRole: AccountRole?
    let context: String
    let counterpartPhotoURL: URL?
    let counterpartId: String?
    let spaceId: String?
    let spaceThumbnailURL: URL?
    var blocked: Bool
    let myLastReadMessageId: Int64
    let counterpartLastReadMessageId: Int64

    init(
        id: String,
        title: String,
        lastMessage: String = "",
        time: String = "",
        unread: Int = 0,
        counterpartRole: AccountRole? = nil,
        context: String = "",
        counterpartPhotoURL: URL? = nil,
        counterpartId: String? = nil,
        spaceId: String? = nil,
        spaceThumbnailURL: URL? = nil,
        blocked: Bool = false,
        myLastReadMessageId: Int64 = 0,
        counterpartLastReadMessageId: Int64 = 0
    ) {
        self.id = id
        self.title = title
        self.lastMessage = lastMessage
        self.time = time
        self.unread = unread
        self.counterpartRole = counterpartRole
        self.context = context
        self.counterpartPhotoURL = counterpartPhotoURL
        self.counterpartId = counterpartId
        self.spaceId = spaceId
        self.spaceThumbnailURL = spaceThumbnailURL
        self.blocked = blocked
        self.myLastReadMessageId = myLastReadMessageId
        self.counterpartLastReadMessageId = counterpartLastReadMessageId
    }
}

struct CommonChatMessage: Identifiable, Equatable, Sendable {
    let id: String
    let conversationId: String
    let senderId: Int64?
    let senderName: String?
    let mine: Bool
    let content: String
    let time: String
    let date: String

    init(
        id: String,
        conversationId: String = "",
        senderId: Int64? = nil,
        senderName: String? = nil,
        mine: Bool = false,
        content: String = "",
        time: String = "",
        date: String = ""
    ) {
        self.id = id
        self.conversationId = conversationId
        self.senderId = senderId
        self.senderName = senderName
        self.mine = mine
        self.content = content
        self.time = time
        self.date = date
    }

    func readBy(counterpartLastReadMessageId: Int64) -> Bool {
        guard mine, let numericId = Int64(id), numericId > 0 else { return false }
        return numericId <= counterpartLastReadMessageId
    }
}

enum CommonQuickTileKind: Equatable, Sendable {
    case applications
    case favorites
    case reviews
    case chats
}

struct CommonQuickTileSpec: Equatable, Sendable {
    let kind: CommonQuickTileKind
    let label: String
}

struct CommonEmptyChatText: Equatable, Sendable {
    let title: String
    let message: String
    let action: String?
}

enum CommonRoleLabels {
    static func unreadLabel(_ count: Int) -> String {
        count > 99 ? "99+" : String(count)
    }

    static func shortRoleLabel(_ role: AccountRole) -> String {
        switch role {
        case .creator: return "창작자"
        case .provider: return "제공자"
        }
    }

    static func mobileRole(from serverRole: String?) -> AccountRole? {
        switch serverRole {
        case "USER": return .creator
        case "PROVIDER": return .provider
        default: return nil
        }
    }

    static func emptyChatText(for role: AccountRole?) -> CommonEmptyChatText {
        switch role {
        case .provider:
            return CommonEmptyChatText(
                title: "아직 대화가 없어요",
                message: "창작자가 신청하거나 문의하면\n여기에서 대화를 이어갈 수 있어요.",
                action: "내 공간 보기"
            )
        case .creator:
            return CommonEmptyChatText(
                title: "아직 대화가 없어요",
                message: "공간 상세에서 제공자에게 문의하면\n여기에서 대화를 이어갈 수 있어요.",
                action: "공간 둘러보기"
            )
        case nil:
            return CommonEmptyChatText(
                title: "아직 대화가 없어요",
                message: "로그인하면 대화를 볼 수 있어요.",
                action: nil
            )
        }
    }

    static func quickTiles(role: AccountRole?, hasFavorites: Bool, hasReviews: Bool) -> [CommonQuickTileSpec] {
        switch role {
        case .provider:
            return [
                CommonQuickTileSpec(kind: .applications, label: "받은 신청"),
                CommonQuickTileSpec(kind: .chats, label: "채팅"),
            ]
        case .creator:
            var tiles = [CommonQuickTileSpec(kind: .applications, label: "신청 내역")]
            if hasFavorites {
                tiles.append(CommonQuickTileSpec(kind: .favorites, label: "찜한 공간"))
            }
            if hasReviews {
                tiles.append(CommonQuickTileSpec(kind: .reviews, label: "내 후기"))
            }
            tiles.append(CommonQuickTileSpec(kind: .chats, label: "채팅"))
            return tiles
        case nil:
            return []
        }
    }
}
