import Foundation

struct APIEnvelope<T: Decodable & Sendable>: Decodable, Sendable {
    let success: Bool
    let data: T?
    let error: APIErrorBody?
}

struct APIErrorBody: Decodable, Sendable {
    let code: String?
    let message: String?
}

struct SystemPingData: Decodable, Sendable {
    let status: String?
}

enum APIClientError: Error, LocalizedError, Sendable {
    case invalidURL
    case unexpectedStatus(Int)
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "잘못된 서버 URL입니다."
        case .unexpectedStatus(let code):
            return "서버 응답 오류 (HTTP \(code))"
        case .serverError(let message):
            return message
        }
    }
}

actor APIClient {
    static let shared = APIClient()

    private let baseURL: URL
    private let session: URLSession
    private let decoder: JSONDecoder

    init(baseURL: URL = AppConfig.apiBaseURL) {
        self.baseURL = baseURL
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = AppConfig.requestTimeout
        configuration.timeoutIntervalForResource = AppConfig.requestTimeout * 2
        self.session = URLSession(configuration: configuration)
        self.decoder = JSONDecoder()
    }

    func ping() async throws -> Bool {
        let url = baseURL.appendingPathComponent("api/v1/system/ping")
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIClientError.unexpectedStatus(-1)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIClientError.unexpectedStatus(http.statusCode)
        }
        let envelope = try decoder.decode(APIEnvelope<SystemPingData>.self, from: data)
        if !envelope.success {
            throw APIClientError.serverError(envelope.error?.message ?? "서버 상태 확인 실패")
        }
        return true
    }
}
