import Foundation

extension Endpoints {
    static func ping() -> Endpoint<PingDTO> {
        return Endpoint(.get, "system/ping", access: .anonymous)
    }
}
