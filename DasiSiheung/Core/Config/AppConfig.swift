import Foundation

enum AppConfig {
    /// Cloudtype 운영 Spring Boot 백엔드 기본 URL
    static let defaultAPIBaseURL = URL(string: "https://port-0-dasi-siheung-backend-mvi7gzqc5a140e65.sel3.cloudtype.app/")!

    static var apiBaseURL: URL {
        if let raw = ProcessInfo.processInfo.environment["DASI_API_BASE_URL"],
           let url = URL(string: raw),
           url.scheme == "https" || url.scheme == "http" {
            return url
        }
        return defaultAPIBaseURL
    }

    static let requestTimeout: TimeInterval = 20
}
