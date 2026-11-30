import Foundation

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

private struct EnvelopeHeader: Decodable {
    let success: Bool?
    let error: APIErrorBody?
}

private struct Payload<T: Decodable>: Decodable { let data: T? }

struct HTTPTransport: Sendable {
    let baseURL: URL
    private let session: URLSession
    private let providerUploads: URLSession

    init(baseURL: URL, configuration: URLSessionConfiguration) {
        self.baseURL = baseURL
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 120
        session = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
        configuration.timeoutIntervalForResource = 300
        providerUploads = URLSession(configuration: configuration, delegate: NoRedirect(), delegateQueue: nil)
    }

    func call<T>(_ endpoint: Endpoint<T>, authorization: String? = nil) async throws -> T {
        let url = baseURL.appending(path: "api/v1").appending(path: endpoint.path)
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw APIError(kind: .invalidResponse)
        }
        if !endpoint.query.items.isEmpty {
            components.queryItems = endpoint.query.items
            components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let finalURL = components.url else { throw APIError(kind: .invalidResponse) }
        var request = URLRequest(url: finalURL)
        request.httpMethod = endpoint.method.rawValue
        request.timeoutInterval = AppConfig.requestTimeout
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        var connection = session
        switch endpoint.body {
        case .json(let body):
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        case .multipart(let upload):
            request.httpBody = upload.data
            request.setValue("multipart/form-data; boundary=\(upload.boundary)", forHTTPHeaderField: "Content-Type")
            request.timeoutInterval = 60
            if endpoint.path.hasPrefix("provider/") { connection = providerUploads }
        case nil: break
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await connection.data(for: request)
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw APIError(kind: .network)
        }
        guard let http = response as? HTTPURLResponse else { throw APIError(kind: .invalidResponse) }
        return try Self.decode(T.self, data: data, status: http.statusCode)
    }

    static func decode<T: Decodable>(_ type: T.Type, data: Data, status: Int) throws -> T {
        let decoder = JSONDecoder()
        let header = try? decoder.decode(EnvelopeHeader.self, from: data)
        guard (200..<300).contains(status) else {
            throw APIError(kind: header?.error == nil ? .http : .server, status: status, body: header?.error)
        }
        if header?.success == false, let error = header?.error {
            throw APIError(kind: .server, status: status, body: error)
        }
        guard header?.success == true, header?.error == nil else {
            throw APIError(kind: .invalidResponse, status: status)
        }
        if let empty = EmptyResponse() as? T { return empty }
        guard let result = try? decoder.decode(Payload<T>.self, from: data).data else {
            throw APIError(kind: .invalidResponse, status: status)
        }
        return result
    }
}
