import Foundation

protocol AuthServicing: Sendable {
    var isDemo: Bool { get }
    func login(email: String, password: String) async throws -> AuthResult
    /// Sends the signup SMS code to a normalized `phone`: `.success` or `.failed`.
    func sendPhoneCode(phone: String) async throws -> AuthResult
    /// Checks the 6-digit `code`: `.verified(token:)` or `.failed`.
    func verifyPhoneCode(phone: String, code: String) async throws -> AuthResult
    func signup(
        role: AccountRole,
        email: String,
        password: String,
        name: String,
        phone: String,
        phoneVerificationToken: String
    ) async throws -> AuthResult
}

protocol RoleStoring: Sendable {
    func loadSavedRole() async throws -> AccountRole?
    func saveRole(_ role: AccountRole) async throws
}
