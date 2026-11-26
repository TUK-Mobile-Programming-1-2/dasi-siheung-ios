import Foundation

extension Endpoints {
    static func options() -> Endpoint<Options> {
        return Endpoint(.get, "options", access: .anonymous)
    }
}
