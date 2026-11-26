import Foundation

enum AccountRole: String, Codable, CaseIterable, Identifiable, Sendable {
    case creator = "CREATOR"
    case provider = "PROVIDER"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .creator: return "창작자 · 이용자"
        case .provider: return "공간 제공자"
        }
    }

    var subtitle: String {
        switch self {
        case .creator: return "시흥의 빈 상가를 찾아 팝업·전시·체험을 열어요"
        case .provider: return "비어 있는 공간을 등록하고 창작자와 연결해요"
        }
    }
}

enum CreatorTab: Hashable, CaseIterable {
    case home
    case community
    case chat
    case activity
    case my

    var title: String {
        switch self {
        case .home: return "홈"
        case .community: return "동네생활"
        case .chat: return "채팅"
        case .activity: return "내 활동"
        case .my: return "마이"
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "house"
        case .community: return "newspaper"
        case .chat: return "bubble.left.and.bubble.right"
        case .activity: return "bookmark"
        case .my: return "person"
        }
    }
}

enum ProviderTab: Hashable, CaseIterable {
    case mySpace
    case requests
    case chat
    case my

    var title: String {
        switch self {
        case .mySpace: return "내 공간"
        case .requests: return "받은 신청"
        case .chat: return "채팅"
        case .my: return "마이"
        }
    }

    var systemImage: String {
        switch self {
        case .mySpace: return "building.2"
        case .requests: return "tray.full"
        case .chat: return "bubble.left.and.bubble.right"
        case .my: return "person"
        }
    }
}
