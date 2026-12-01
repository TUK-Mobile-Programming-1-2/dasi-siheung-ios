import Foundation

protocol AccountServiceProtocol: Sendable {
    func fetchMe(roleFallback: AccountRole?) async throws -> CommonMyProfile
    func uploadProfileImage(_ data: Data, roleFallback: AccountRole?) async throws -> CommonMyProfile
    func deleteProfileImage(roleFallback: AccountRole?) async throws -> CommonMyProfile
    func fetchNotificationSettings() async throws -> CommonNotificationSettings
    func updateNotificationSettings(_ settings: CommonNotificationSettings) async throws -> CommonNotificationSettings
    func changePassword(current: String, new: String) async throws
    func withdraw(password: String) async -> WithdrawResult
    func logout() async throws
}

struct LiveAccountService: AccountServiceProtocol {
    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func fetchMe(roleFallback: AccountRole?) async throws -> CommonMyProfile {
        let dto = try await client.send(Endpoints.me())
        return Self.mapProfile(dto, roleFallback: roleFallback)
    }

    func uploadProfileImage(_ data: Data, roleFallback: AccountRole?) async throws -> CommonMyProfile {
        let endpoint = try Endpoints.uploadProfileImage(image: data)
        let dto = try await client.send(endpoint)
        return Self.mapProfile(dto, roleFallback: roleFallback)
    }

    func deleteProfileImage(roleFallback: AccountRole?) async throws -> CommonMyProfile {
        let dto = try await client.send(Endpoints.deleteProfileImage())
        return Self.mapProfile(dto, roleFallback: roleFallback)
    }

    func fetchNotificationSettings() async throws -> CommonNotificationSettings {
        let body = try await client.send(Endpoints.notificationSettings())
        return Self.mapNotificationSettings(body)
    }

    func updateNotificationSettings(_ settings: CommonNotificationSettings) async throws -> CommonNotificationSettings {
        let body = NotificationSettingsBody(
            push: settings.push,
            chat: settings.chat,
            activity: settings.activity,
            favoriteSpace: settings.favoriteSpace,
            marketing: settings.marketing,
            dndEnabled: settings.dndEnabled,
            dndStartHour: settings.dndStartHour,
            dndEndHour: settings.dndEndHour
        )
        let saved = try await client.send(Endpoints.updateNotificationSettings(body: body))
        return Self.mapNotificationSettings(saved)
    }

    func changePassword(current: String, new: String) async throws {
        do {
            _ = try await client.send(
                Endpoints.changePassword(body: ChangePasswordRequest(currentPassword: current, newPassword: new))
            )
        } catch let error as APIError {
            throw Self.mapPasswordError(error)
        }
    }

    func withdraw(password: String) async -> WithdrawResult {
        do {
            try await client.withdraw(password: password)
            return .accepted
        } catch {
            return Self.mapWithdrawError(error)
        }
    }

    func logout() async throws {
        _ = try await client.logout()
    }

    static func mapProfile(_ dto: MyProfileDTO, roleFallback: AccountRole?) -> CommonMyProfile {
        CommonMyProfile(
            name: dto.name,
            nickname: dto.name,
            intro: "",
            role: CommonRoleLabels.mobileRole(from: dto.role) ?? roleFallback,
            loginId: dto.email,
            region: "",
            joinedAt: CommonFormatters.dotDate(dto.createdAt),
            maskedPhone: CommonFormatters.maskPhone(dto.phone),
            photoURL: CommonFormatters.resolveImageURL(dto.profileImageUrl)
        )
    }

    static func mapNotificationSettings(_ body: NotificationSettingsBody) -> CommonNotificationSettings {
        CommonNotificationSettings(
            push: body.push,
            chat: body.chat,
            activity: body.activity,
            favoriteSpace: body.favoriteSpace,
            marketing: body.marketing,
            dndEnabled: body.dndEnabled,
            dndStartHour: body.dndStartHour,
            dndEndHour: body.dndEndHour
        )
    }

    static func mapPasswordError(_ error: APIError) -> Error {
        let message = error.body?.message?.trimmingCharacters(in: .whitespacesAndNewlines)
        let nonEmpty = (message?.isEmpty == false) ? message : nil
        switch error.body?.code {
        case "PASSWORD_MISMATCH":
            return AccountServiceError.fieldError(
                field: "currentPassword",
                message: nonEmpty ?? "현재 비밀번호가 일치하지 않아요"
            )
        case "SAME_AS_CURRENT_PASSWORD":
            return AccountServiceError.fieldError(
                field: "newPassword",
                message: nonEmpty ?? "현재 비밀번호와 다른 비밀번호를 써 주세요"
            )
        case "INVALID_INPUT":
            if let first = error.body?.fieldErrors?.first,
               let reason = first.reason,
               !reason.isEmpty {
                return AccountServiceError.fieldError(field: first.field ?? "", message: reason)
            }
            return error
        default:
            return error
        }
    }

    static func mapWithdrawError(_ error: Error) -> WithdrawResult {
        guard let apiError = error as? APIError else {
            return .unavailable
        }
        switch apiError.body?.code {
        case "MEMBER_NOT_FOUND":
            return .accepted
        case "PASSWORD_MISMATCH":
            return .wrongPassword
        case "WITHDRAWAL_BLOCKED_BY_APPLICATION":
            return .blockedByReservation
        default:
            return .unavailable
        }
    }
}
