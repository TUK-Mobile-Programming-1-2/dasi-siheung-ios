import Foundation

/// 내 활동 상단 3탭.
enum ActivityTab: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case applications = 0
    case favorites = 1
    case reviews = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .applications: return "신청 내역"
        case .favorites: return "찜한 공간"
        case .reviews: return "내 후기"
        }
    }
}

/// 신청 내역 상태 필터 칩 6개.
enum ActivityApplicationFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all = "전체"
    case waiting = "신청·대기"
    case confirmed = "예약 확정"
    case completed = "이용 완료"
    case autoClosed = "자동 취소"
    case rejected = "거절"

    var id: String { rawValue }
    var label: String { rawValue }

    func matches(_ application: ActivityApplication) -> Bool {
        switch self {
        case .all: return true
        case .waiting: return application.status == .reviewing
        case .confirmed: return application.status == .confirmed
        case .completed: return application.status == .completed
        case .autoClosed: return application.status == .autoClosed
        case .rejected: return application.status == .rejected
        }
    }
}

/// 신청 상태(서버 상태 + 이용 종료일 기준).
enum ActivityApplicationStatus: String, Equatable, Hashable, Sendable {
    case reviewing
    case confirmed
    case completed
    case rejected
    case canceled
    case autoClosed

    static func map(server: String, endDate: Date, today: Date) -> Self {
        let cal = CommonFormatters.seoulCalendar
        switch server {
        case "PENDING":
            return .reviewing
        case "APPROVED":
            return cal.startOfDay(for: endDate) < cal.startOfDay(for: today) ? .completed : .confirmed
        case "REJECTED":
            return .rejected
        case "CANCELLED":
            return .canceled
        case "CLOSED":
            return .autoClosed
        default:
            return .reviewing
        }
    }
}

/// 가격 협의 상태.
enum ActivityNegotiationStatus: String, Equatable, Hashable, Sendable {
    case none
    case waitingProvider
    case waitingApplicant
    case agreed
    case offerRejected

    static func map(server: String?) -> Self {
        switch server {
        case "WAITING_PROVIDER": return .waitingProvider
        case "WAITING_APPLICANT": return .waitingApplicant
        case "AGREED": return .agreed
        case "OFFER_REJECTED": return .offerRejected
        default: return .none
        }
    }
}

/// 내 활동에서 사용하는 이용 신청 요약/상세 모델.
struct ActivityApplication: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let spaceId: String
    let spaceName: String
    let activitySummary: String
    let startDate: Date
    let endDate: Date
    let days: Int
    let proposedPrice: Int
    let finalPrice: Int?
    let appliedAt: String
    let conflictAt: String?
    let completedAt: Date?
    let status: ActivityApplicationStatus
    let negotiation: ActivityNegotiationStatus
    let respondingSide: String?
    let thumbnailURL: URL?

    var awaitingMyAnswer: Bool {
        status == .reviewing && (negotiation == .waitingApplicant || respondingSide == "APPLICANT")
    }

    var periodLabel: String {
        let cal = CommonFormatters.seoulCalendar
        if cal.isDate(startDate, inSameDayAs: endDate) {
            return "\(CommonFormatters.md(startDate)) (1일)"
        }
        return "\(CommonFormatters.md(startDate)) ~ \(CommonFormatters.md(endDate)) (\(days)일)"
    }
}

/// 찜한 공간 항목.
struct ActivityFavoriteSpace: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let spaceId: Int64
    let name: String
    let regionCode: String?
    let regionLabel: String
    let activityCodes: [String]
    let areaSqm: Int
    let capacity: Int
    let pricePerDay: Int?
    var priceUnit: String = "일"
    let thumbnailURL: URL?
    let paused: Bool
}

/// '찜한 공간과 비슷한 곳' 추천 정보.
struct ActivitySimilarSuggestion: Equatable, Hashable, Sendable {
    let regionLabels: [String]
    let activityLabel: String
    let count: Int
    var regionCodes: [String] = []
    var activityCode: String = ""
}

/// 후기 첨부 사진 항목(원격 URL / 로컬 Data 분리).
enum ReviewPhotoItem: Identifiable, Equatable, Hashable, Sendable {
    case remote(URL)
    case local(id: UUID, data: Data)

    var id: String {
        switch self {
        case .remote(let url):
            return "remote-\(url.absoluteString)"
        case .local(let id, _):
            return "local-\(id.uuidString)"
        }
    }

    var remoteURL: URL? {
        if case .remote(let url) = self { return url }
        return nil
    }

    var localData: Data? {
        if case .local(_, let data) = self { return data }
        return nil
    }
}

/// 후기 작성 정책 및 기한 계산 규칙.
enum ReviewRules {
    static let windowDays = 14
    static let minLength = 10
    static let maxLength = 1000
    static let photoMax = 5

    static let ratingWords: [Int: String] = [
        1: "별로였어요",
        2: "아쉬웠어요",
        3: "보통이에요",
        4: "좋았어요",
        5: "아주 좋았어요",
    ]

    static func reviewDeadline(completedAt: Date?, endDate: Date) -> Date {
        let cal = CommonFormatters.seoulCalendar
        let base = cal.startOfDay(for: completedAt ?? endDate)
        return cal.date(byAdding: .day, value: windowDays, to: base) ?? base
    }

    static func reviewDaysLeft(
        status: ActivityApplicationStatus,
        completedAt: Date?,
        endDate: Date,
        today: Date
    ) -> Int? {
        guard status == .completed else { return nil }
        let cal = CommonFormatters.seoulCalendar
        let todayStart = cal.startOfDay(for: today)
        let deadlineStart = cal.startOfDay(for: reviewDeadline(completedAt: completedAt, endDate: endDate))
        return cal.dateComponents([.day], from: todayStart, to: deadlineStart).day
    }

    static func formatDaysLeft(_ days: Int) -> String {
        days <= 0 ? "오늘까지" : "\(days)일 남음"
    }
}

/// 내가 작성한 후기 모델.
struct ActivityMyReview: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let applicationId: String
    let spaceId: String
    let spaceName: String
    let activity: String
    let usedAt: Date
    let usedDays: Int
    let rating: Int
    let text: String
    let photos: [URL]
    let writtenAt: Date
}

/// 후기 쓰기·수정 초안.
struct ActivityReviewDraft: Equatable, Sendable {
    let applicationId: String
    var reviewId: String? = nil
    var rating: Int = 0
    var text: String = ""
    var photos: [ReviewPhotoItem] = []

    var canSubmit: Bool {
        (1...5).contains(rating)
            && text.trimmingCharacters(in: .whitespacesAndNewlines).count >= ReviewRules.minLength
    }
}

/// 내 활동 화면 전체 스냅샷 및 파생 계산.
struct ActivityState: Equatable, Sendable {
    var tab: ActivityTab = .applications
    var filter: ActivityApplicationFilter = .all
    var applications: CommonLoadState<[ActivityApplication]> = .pending
    var favorites: CommonLoadState<[ActivityFavoriteSpace]> = .pending
    var similar: ActivitySimilarSuggestion? = nil
    var editingFavorites: Bool = false
    var selectedFavorites: Set<String> = []
    var reviews: [ActivityMyReview] = []
    var reviewsFailed: Bool = false
    var deleteTarget: ActivityMyReview? = nil
    var today: Date = Date()

    private var loadedApplications: [ActivityApplication] {
        applications.dataOrNil ?? []
    }

    func count(_ filter: ActivityApplicationFilter) -> Int {
        loadedApplications.filter { filter.matches($0) }.count
    }

    var visibleApplications: [ActivityApplication] {
        loadedApplications.filter { filter.matches($0) }
    }

    func reviewOf(applicationId: String) -> ActivityMyReview? {
        reviews.first { $0.applicationId == applicationId }
    }

    /// 이용 완료 후 14일 이내이면서 아직 후기를 작성하지 않은 신청 목록.
    var writable: [ActivityApplication] {
        loadedApplications.filter { app in
            let daysLeft = ReviewRules.reviewDaysLeft(
                status: app.status,
                completedAt: app.completedAt,
                endDate: app.endDate,
                today: today
            ) ?? -1
            return daysLeft >= 0 && reviewOf(applicationId: app.id) == nil
        }
    }
}
