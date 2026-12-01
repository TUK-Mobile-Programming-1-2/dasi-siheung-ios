import Foundation

protocol AuthServicing: Sendable {
    var isDemo: Bool { get }
    func login(email: String, password: String) async throws -> AuthResult
    func signup(
        role: AccountRole,
        email: String,
        password: String,
        name: String,
        phone: String
    ) async throws -> AuthResult
}

protocol RoleStoring: Sendable {
    func loadSavedRole() async throws -> AccountRole?
    func saveRole(_ role: AccountRole) async throws
}
