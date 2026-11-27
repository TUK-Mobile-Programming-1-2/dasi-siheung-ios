import Foundation

struct CommonMyProfile: Equatable, Sendable {
    var name: String
    var nickname: String
    var intro: String
    var role: AccountRole?
    var loginId: String
    var region: String
    var joinedAt: String
    var maskedPhone: String
    var photoURL: URL?

    static func blank(role: AccountRole?) -> CommonMyProfile {
        CommonMyProfile(
            name: "",
            nickname: "",
            intro: "",
            role: role,
            loginId: "",
            region: "",
            joinedAt: "",
            maskedPhone: "",
            photoURL: nil
        )
    }
}

struct CommonNotificationSettings: Equatable, Sendable {
    var push: Bool = true
    var chat: Bool = true
    var activity: Bool = true
    var favoriteSpace: Bool = false
    var marketing: Bool = false
    var dndEnabled: Bool = true
    var dndStartHour: Int = 22
    var dndEndHour: Int = 8
}

enum WithdrawResult: Equatable, Sendable {
    case accepted
    case blockedByReservation
    case wrongPassword
    case unavailable
}

enum AccountServiceError: Error, Equatable, Sendable {
    case fieldError(field: String, message: String)
    case photoLimitExceeded
    case pendingBackend
    case unavailable
}
