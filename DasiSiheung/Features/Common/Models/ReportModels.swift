import Foundation

enum CommonReportKinds {
    static let space = "space"
    static let post = "post"
    static let comment = "comment"
    static let chat = "chat"
    static let user = "user"
}

struct CommonReportTarget: Hashable, Sendable {
    let kind: String
    let id: String
    let title: String
}

struct CommonReportReason: Identifiable, Hashable, Sendable {
    let code: String
    let title: String
    let description: String

    var id: String { code }

    init(code: String, title: String, description: String = "") {
        self.code = code
        self.title = title
        self.description = description
    }
}

enum CommonReportPhase: Equatable, Sendable {
    case editing
    case sending
    case done
    case failed
}

enum CommonReportStatus: String, Equatable, Sendable {
    case reviewing
    case done
    case dismissed
    case unknown

    var label: String {
        switch self {
        case .reviewing: return "검토 중"
        case .done: return "처리 완료"
        case .dismissed: return "기각"
        case .unknown: return ""
        }
    }
}

struct CommonMyReport: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let date: String
    let title: String
    let result: String
    let status: CommonReportStatus
    let targetKind: String
    let targetTitle: String
    let reason: String
    let detail: String
    let reportedAt: String
}

enum CommonReportCatalog {
    static let allReasons: [CommonReportReason] = [
        CommonReportReason(code: "FRAUD", title: "사기 · 권한 없는 공간"),
        CommonReportReason(code: "FALSE_INFORMATION", title: "허위 정보"),
        CommonReportReason(code: "ABUSIVE", title: "욕설 · 비방"),
        CommonReportReason(code: "SPAM", title: "광고 · 도배"),
        CommonReportReason(code: "INAPPROPRIATE", title: "부적절한 내용"),
        CommonReportReason(code: "OTHER", title: "기타"),
    ]

    static func reportReasons(for kind: String) -> [CommonReportReason] {
        targetType(for: kind) == nil ? [] : allReasons
    }

    static func targetType(for kind: String) -> String? {
        switch kind {
        case CommonReportKinds.space: return "SPACE"
        case CommonReportKinds.post: return "POST"
        case CommonReportKinds.comment: return "COMMENT"
        case CommonReportKinds.user: return "MEMBER"
        default: return nil
        }
    }

    static func targetKindLabel(for kind: String) -> String {
        switch kind {
        case CommonReportKinds.post: return "게시글"
        case CommonReportKinds.comment: return "댓글"
        case CommonReportKinds.chat: return "채팅"
        case CommonReportKinds.user: return "사용자"
        default: return "공간"
        }
    }

    static func mapMyReport(_ dto: MyReportResponse) -> CommonMyReport {
        let kind: String
        switch dto.targetType {
        case "SPACE": kind = "공간"
        case "POST": kind = "게시글"
        case "COMMENT": kind = "댓글"
        case "MEMBER": kind = "사용자"
        default: kind = "대상"
        }

        let reasonLabel = allReasons.first(where: { $0.code == dto.reason })?.title
        let status: CommonReportStatus
        let statusText: String?
        switch dto.status {
        case "PENDING":
            status = .reviewing
            statusText = "처리를 기다리고 있어요"
        case "RESOLVED":
            status = .done
            statusText = "조치가 완료됐어요"
        case "DISMISSED":
            status = .dismissed
            statusText = "검토 결과 기각됐어요"
        default:
            status = .unknown
            statusText = nil
        }

        let targetTitle = dto.targetSummary ?? "삭제된 대상"
        let resultLine = [reasonLabel, statusText].compactMap { $0 }.joined(separator: " · ")
        let day = CommonFormatters.dayLabel(dto.createdAt ?? "")
        let clock = CommonFormatters.clockTime(dto.createdAt ?? "")
        let reportedAt = [day, clock].filter { !$0.isEmpty }.joined(separator: " ")

        return CommonMyReport(
            id: String(dto.id),
            date: CommonFormatters.dotDate(dto.createdAt),
            title: "\(kind) · \(targetTitle)",
            result: resultLine,
            status: status,
            targetKind: kind,
            targetTitle: targetTitle,
            reason: reasonLabel ?? "",
            detail: dto.detail ?? "",
            reportedAt: reportedAt
        )
    }
}
