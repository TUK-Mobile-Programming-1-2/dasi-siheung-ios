import Foundation

/// 동네생활 게시글 분류 5개(서버 `postCategories` 코드와 동일).
enum CommunityPostCategory: String, CaseIterable, Identifiable, Hashable, Sendable {
    case NOTICE
    case LOCAL_NEWS
    case SPACE_STORY
    case RECRUIT
    case QUESTION

    var id: String { rawValue }

    var label: String {
        switch self {
        case .NOTICE: return "공지"
        case .LOCAL_NEWS: return "시흥 지역 소식"
        case .SPACE_STORY: return "공간 활용 이야기"
        case .RECRUIT: return "팀·협업 모집"
        case .QUESTION: return "질문"
        }
    }

    /// 일반 회원이 글쓰기에서 고를 수 있는 분류(`NOTICE` 제외).
    static var writableCases: [CommunityPostCategory] {
        allCases.filter { $0 != .NOTICE }
    }

    init(serverCode: String?) {
        self = Self(rawValue: serverCode ?? "") ?? .LOCAL_NEWS
    }
}

/// 게시글에 첨부된 원격 사진 메타데이터.
struct CommunityPostPhoto: Identifiable, Equatable, Hashable, Sendable {
    let id: Int64
    let url: URL
}

/// 동네생활 게시글 모델.
struct CommunityPost: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    var category: CommunityPostCategory
    var regionLabel: String? = nil
    var title: String
    var summary: String
    var body: String
    var author: String
    var postedAgo: String
    var commentCount: Int
    var tag: String? = nil
    var photoCount: Int = 0
    var photos: [CommunityPostPhoto] = []
    var thumbnailURL: URL? = nil
    var mine: Bool = false
    var authorId: Int64? = nil

    var subLabel: String {
        tag ?? category.label
    }

    var photoURLs: [URL] {
        photos.map(\.url)
    }
}

/// 게시글 댓글 모델.
struct CommunityComment: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    var author: String
    var text: String
    var byPostAuthor: Bool = false
    var mine: Bool = false
    var authorId: Int64? = nil
    var edited: Bool = false
}

/// 글쓰기·수정 화면에서 다루는 첨부 사진 항목.
/// 기존 서버 사진(`existing`)의 ID·원격 URL과 새로 고른 로컬 사진(`local`) 데이터를 분리해 유지한다.
enum PostPhotoItem: Identifiable, Equatable, Hashable, Sendable {
    case existing(photoId: Int64, url: URL)
    case local(id: UUID, data: Data)

    var id: String {
        switch self {
        case .existing(let photoId, let url):
            return "existing-\(photoId)-\(url.absoluteString)"
        case .local(let id, _):
            return "local-\(id.uuidString)"
        }
    }

    var existingPhotoId: Int64? {
        if case .existing(let photoId, _) = self { return photoId }
        return nil
    }

    var existingURL: URL? {
        if case .existing(_, let url) = self { return url }
        return nil
    }

    var localData: Data? {
        if case .local(_, let data) = self { return data }
        return nil
    }
}

/// 글쓰기·수정 초안 상태.
struct CommunityPostDraft: Equatable, Sendable {
    static let titleMin = 2
    static let titleMax = 100
    static let bodyMax = 5000
    static let photoMax = 5

    var category: CommunityPostCategory? = .LOCAL_NEWS
    var title: String = ""
    var body: String = ""
    var photos: [PostPhotoItem] = []
    var removedPhotoIds: [Int64] = []
    var editingId: String? = nil
    var savedBody: PostRequest?
    var photoIDsBeforeUpload: Set<Int64>?

    var isComplete: Bool {
        guard let category, category != .NOTICE else { return false }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedTitle.count >= Self.titleMin && !trimmedBody.isEmpty
    }

    var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && photos.isEmpty
            && removedPhotoIds.isEmpty
    }
}

/// 피드 조회 조건. `category`가 `nil`이면 '전체'.
struct CommunityFeedFilter: Equatable, Sendable {
    var category: CommunityPostCategory? = nil
    var keyword: String = ""
}

/// 피드 한 페이지 응답.
struct CommunityPostPage: Equatable, Sendable {
    let items: [CommunityPost]
    let hasMore: Bool
}

/// 댓글 한 페이지 응답.
struct CommunityCommentPage: Equatable, Sendable {
    let items: [CommunityComment]
    let hasMore: Bool
}

/// 글 상세 + 첫 댓글 페이지 응답.
struct CommunityPostDetail: Equatable, Sendable {
    var post: CommunityPost
    var comments: [CommunityComment]
    var hasMoreComments: Bool
}
