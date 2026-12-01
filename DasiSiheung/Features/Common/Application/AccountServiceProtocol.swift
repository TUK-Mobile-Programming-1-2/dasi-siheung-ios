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
