import Foundation

extension Endpoints {
    static func faqs(category: String? = nil) -> Endpoint<[FaqResponse]> {
        var query = APIQuery()
        query.add("category", category)
        return Endpoint(.get, "faqs", query: query, access: .anonymous)
    }
}
