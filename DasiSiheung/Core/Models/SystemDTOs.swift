import Foundation

struct PingDTO: Codable, Sendable {
    var status: String = ""
    var serverTime: String?
}

extension PingDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        status = try values.decodeIfPresent(String.self, forKey: .status) ?? ""
        serverTime = try values.decodeIfPresent(String.self, forKey: .serverTime)
    }
}
