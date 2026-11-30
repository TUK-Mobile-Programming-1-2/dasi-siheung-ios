import Foundation

struct FaqResponse: Codable, Sendable {
    var id: Int64 = 0
    var category: String?
    var question: String?
    var answer: String?
}

extension FaqResponse {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(Int64.self, forKey: .id) ?? 0
        category = try values.decodeIfPresent(String.self, forKey: .category)
        question = try values.decodeIfPresent(String.self, forKey: .question)
        answer = try values.decodeIfPresent(String.self, forKey: .answer)
    }
}
