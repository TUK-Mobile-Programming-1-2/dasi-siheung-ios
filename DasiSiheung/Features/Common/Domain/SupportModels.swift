import Foundation

struct CommonNotice: Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let tag: String
    let title: String
    let date: String
    let body: [String]
}

struct CommonFaq: Identifiable, Equatable, Sendable {
    let id: Int64
    let question: String
    let answer: String
    let category: String?
}

struct InquiryReceipt: Codable, Equatable, Sendable {
    let id: Int64
    let ownerId: Int64
}

struct PendingInquiryUpload: Codable, Equatable, Sendable {
    let receipt: InquiryReceipt
    let type: String
    let content: String
    let photosData: [Data]
}

struct InquiryHistoryEntry: Identifiable, Equatable, Hashable, Sendable {
    let id: Int64
    let category: String
    let content: String
    let status: String?
    let createdDate: String?
    let answer: String?
    let answeredDate: String?
    let photoCount: Int?

    var previewTitle: String {
        let firstLine = content
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
        if firstLine.isEmpty {
            return category
        }
        if firstLine.count > 60 {
            return String(firstLine.prefix(60)) + "…"
        }
        return firstLine
    }
}

enum ActivityPhotoPhase: String, CaseIterable, Sendable {
    case before = "BEFORE"
    case after = "AFTER"
}

struct RecordedPhoto: Identifiable, Equatable, Sendable {
    let id: Int64
    let phase: ActivityPhotoPhase
    let url: URL
    let uploaderName: String
    let createdAt: String
}

struct LocalPickedPhoto: Identifiable, Equatable, Sendable {
    let id: String
    let data: Data
}

let commonInquiryTypes: [String] = ["신청·예약", "결제·환불", "계정", "공간 정보", "기타"]

enum InquiryCategoryError: Error, Equatable, Sendable {
    case unknownCategory
}

func commonInquiryCategory(for type: String) throws -> String {
    switch type {
    case "신청·예약", "APPLICATION": return "APPLICATION"
    case "결제·환불", "PAYMENT": return "PAYMENT"
    case "계정", "ACCOUNT": return "ACCOUNT"
    case "공간 정보", "SPACE": return "SPACE"
    case "기타", "ETC": return "ETC"
    default: throw InquiryCategoryError.unknownCategory
    }
}

func commonInquiryTypeLabel(for serverCategory: String?) -> String {
    guard let serverCategory else { return "문의" }
    for type in commonInquiryTypes {
        if (try? commonInquiryCategory(for: type)) == serverCategory {
            return type
        }
    }
    return "문의"
}
