import Foundation

struct InquiryPhoto: Codable, Sendable {
    var id: Int64?
    var url: String?
}

struct InquiryRequest: Codable, Sendable {
    var category: String
    var content: String
}

struct InquiryResponse: Codable, Sendable {
    var id: Int64?
    var category: String?
    var content: String?
    var status: String?
    var answer: String?
    var answeredAt: String?
    var photoCount: Int?
    var photos: [InquiryPhoto]?
    var createdAt: String?
}
