import Foundation

struct APIErrorBody: Codable, Sendable {
    struct FieldError: Codable, Sendable {
        let field: String?
        let reason: String?
    }

    var code: String?
    var message: String?
    var fieldErrors: [FieldError]?
}

struct APIError: LocalizedError, Sendable {
    enum Kind: String { case network = "NETWORK", http = "HTTP", server = "SERVER", invalidResponse = "PROTOCOL" }
    let kind: Kind
    var status: Int?
    var body: APIErrorBody?

    static let unauthorized = APIError(kind: .http, status: 401)
    static let fileTooLarge = APIError(kind: .network, body: APIErrorBody(code: "FILE_TOO_LARGE"))
    static let unsupported = APIError(kind: .server, body: APIErrorBody(code: "UNSUPPORTED_ACCOUNT"))

    var isDefiniteWriteRejection: Bool {
        guard let status else { return false }
        return (400..<500).contains(status) && status != 408
    }

    var errorDescription: String? {
        switch body?.code {
        case "INVALID_CREDENTIALS": return "이메일 또는 비밀번호를 확인해 주세요"
        case "DUPLICATE_EMAIL": return "이미 가입된 이메일이에요"
        case "ACCOUNT_SUSPENDED": return "이용이 정지된 계정이에요"
        case "INVALID_INPUT": return body?.fieldErrors?.first?.reason ?? "입력한 내용을 확인해 주세요"
        case "UNSUPPORTED_ACCOUNT": return "이 앱에서 사용할 수 없는 계정이에요"
        case "FILE_TOO_LARGE": return "파일 용량을 확인해 주세요"
        default:
            if kind == .network { return "네트워크 연결을 확인하고 다시 시도해 주세요" }
            return body?.message ?? "요청을 처리하지 못했어요. 잠시 후 다시 시도해 주세요"
        }
    }
}
