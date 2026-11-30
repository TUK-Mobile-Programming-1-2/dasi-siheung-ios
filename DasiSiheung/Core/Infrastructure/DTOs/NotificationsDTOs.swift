import Foundation

struct NotificationDTO: Codable, Sendable {
    var id: Int64
    var type: String = ""
    var title: String = ""
    var body: String = ""
    var applicationId: Int64?
    var read: Bool = false
    var readAt: String?
    var createdAt: String?
}

extension NotificationDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        type = try values.decodeIfPresent(String.self, forKey: .type) ?? ""
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
        body = try values.decodeIfPresent(String.self, forKey: .body) ?? ""
        applicationId = try values.decodeIfPresent(Int64.self, forKey: .applicationId)
        read = try values.decodeIfPresent(Bool.self, forKey: .read) ?? false
        readAt = try values.decodeIfPresent(String.self, forKey: .readAt)
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
    }
}
