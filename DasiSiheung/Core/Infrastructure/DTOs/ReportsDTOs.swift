import Foundation

struct MyReportResponse: Codable, Sendable {
    var id: Int64
    var targetType: String?
    var targetId: Int64?
    var targetSummary: String?
    var reason: String?
    var detail: String?
    var status: String?
    var photoCount: Int = 0
    var createdAt: String?
    var resolvedAt: String?
}

extension MyReportResponse {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        targetType = try values.decodeIfPresent(String.self, forKey: .targetType)
        targetId = try values.decodeIfPresent(Int64.self, forKey: .targetId)
        targetSummary = try values.decodeIfPresent(String.self, forKey: .targetSummary)
        reason = try values.decodeIfPresent(String.self, forKey: .reason)
        detail = try values.decodeIfPresent(String.self, forKey: .detail)
        status = try values.decodeIfPresent(String.self, forKey: .status)
        photoCount = try values.decodeIfPresent(Int.self, forKey: .photoCount) ?? 0
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        resolvedAt = try values.decodeIfPresent(String.self, forKey: .resolvedAt)
    }
}

struct ReportDTO: Codable, Sendable {
    var id: Int64
    var targetType: String?
    var targetId: Int64?
    var reason: String?
    var detail: String?
    var status: String?
    var photos: [ReportPhotoResponse] = []
    var createdAt: String?
}

extension ReportDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        targetType = try values.decodeIfPresent(String.self, forKey: .targetType)
        targetId = try values.decodeIfPresent(Int64.self, forKey: .targetId)
        reason = try values.decodeIfPresent(String.self, forKey: .reason)
        detail = try values.decodeIfPresent(String.self, forKey: .detail)
        status = try values.decodeIfPresent(String.self, forKey: .status)
        photos = try values.decodeIfPresent([ReportPhotoResponse].self, forKey: .photos) ?? []
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
    }
}

struct ReportPhotoResponse: Codable, Sendable {
    var id: Int64
    var url: String?
}

struct ReportRequest: Codable, Sendable {
    var targetType: String
    var targetId: Int64
    var reason: String
    var detail: String?
}
