import Foundation

struct ReviewRequest: Codable, Sendable {
    var rating: Int
    var content: String
}

struct ReviewDTO: Codable, Sendable {
    var id: Int64
    var spaceId: Int64 = 0
    var spaceTitle: String = ""
    var applicationId: Int64 = 0
    var reviewerName: String = ""
    var activityType: String?
    var startDate: String?
    var endDate: String?
    var rating: Int = 0
    var content: String = ""
    var reply: String?
    var repliedAt: String?
    var createdAt: String?
    var updatedAt: String?
}

extension ReviewDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        spaceId = try values.decodeIfPresent(Int64.self, forKey: .spaceId) ?? 0
        spaceTitle = try values.decodeIfPresent(String.self, forKey: .spaceTitle) ?? ""
        applicationId = try values.decodeIfPresent(Int64.self, forKey: .applicationId) ?? 0
        reviewerName = try values.decodeIfPresent(String.self, forKey: .reviewerName) ?? ""
        activityType = try values.decodeIfPresent(String.self, forKey: .activityType)
        startDate = try values.decodeIfPresent(String.self, forKey: .startDate)
        endDate = try values.decodeIfPresent(String.self, forKey: .endDate)
        rating = try values.decodeIfPresent(Int.self, forKey: .rating) ?? 0
        content = try values.decodeIfPresent(String.self, forKey: .content) ?? ""
        reply = try values.decodeIfPresent(String.self, forKey: .reply)
        repliedAt = try values.decodeIfPresent(String.self, forKey: .repliedAt)
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        updatedAt = try values.decodeIfPresent(String.self, forKey: .updatedAt)
    }
}

struct ReviewReplyRequest: Codable, Sendable {
    var content: String
}
