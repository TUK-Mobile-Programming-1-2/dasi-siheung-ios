import Foundation

enum Endpoints {}
enum HTTPMethod: String, Sendable {
    case get = "GET", post = "POST", put = "PUT", patch = "PATCH", delete = "DELETE"
}

enum APIAccess: Sendable { case anonymous, optional, authenticated }
enum APIBody: Sendable {
    case json(any Encodable & Sendable)
    case multipart(Multipart)
}

struct APIQuery: Sendable {
    var items: [URLQueryItem] = []

    mutating func add<T: LosslessStringConvertible>(_ name: String, _ value: T?) {
        if let value { items.append(URLQueryItem(name: name, value: String(value))) }
    }

    mutating func add(_ name: String, _ values: [String]?) {
        for value in values ?? [] { add(name, value) }
    }
}

struct Endpoint<Response: Codable & Sendable>: Sendable {
    let method: HTTPMethod
    let path: String
    let query: APIQuery
    let body: APIBody?
    let access: APIAccess

    init(_ method: HTTPMethod, _ path: String, query: APIQuery = APIQuery(),
         body: APIBody? = nil, access: APIAccess = .authenticated) {
        self.method = method
        self.path = path
        self.query = query
        self.body = body
        self.access = access
    }
}

struct EmptyResponse: Codable, Sendable {}

struct Page<Item: Codable & Sendable>: Codable, Sendable {
    let content: [Item]
    let page: Int
    let size: Int
    let totalElements: Int64
    let totalPages: Int
    let hasNext: Bool
}
