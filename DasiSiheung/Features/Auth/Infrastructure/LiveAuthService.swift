import Foundation

/// Live `AuthServicing` implementation backed by `APIClient`.
struct LiveAuthService: AuthServicing {
    let isDemo: Bool = false
    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func login(email: String, password: String) async throws -> AuthResult {
        do {
            let snapshot = try await client.login(email: email, password: password)
            return .success(role: snapshot.identity?.role)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return Self.mapError(error)
        }
    }

    func sendPhoneCode(phone: String) async throws -> AuthResult {
        do {
            _ = try await client.send(Endpoints.sendPhoneOtp(body: PhoneOtpRequest(phone: phone)))
            return .success()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return Self.mapError(error)
        }
    }

    func verifyPhoneCode(phone: String, code: String) async throws -> AuthResult {
        do {
            let body = PhoneOtpVerifyRequest(phone: phone, code: code)
            let verification = try await client.send(Endpoints.verifyPhoneOtp(body: body))
            return .verified(token: verification.phoneVerificationToken)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return Self.mapError(error)
        }
    }

    func signup(
        role: AccountRole,
        email: String,
        password: String,
        name: String,
        phone: String,
        phoneVerificationToken: String
    ) async throws -> AuthResult {
        do {
            let body = SignupRequest(
                email: email,
                password: password,
                name: name,
                phone: phone,
                phoneVerificationToken: phoneVerificationToken,
                role: role.signupRole
            )
            _ = try await client.send(Endpoints.signup(body: body))
            return .success(role: role)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return Self.mapError(error)
        }
    }

    static func mapError(_ error: Error) -> AuthResult {
        guard let apiError = error as? APIError else {
            return .failed(.unknown)
        }
        switch apiError.body?.code {
        case "INVALID_CREDENTIALS":
            return .failed(.invalidCredentials)
        case "DUPLICATE_EMAIL":
            return .failed(.duplicateEmail)
        case "ACCOUNT_SUSPENDED":
            return .failed(.suspended)
        case "UNSUPPORTED_ACCOUNT":
            return .failed(.unsupportedAccount)
        case "INVALID_OTP_CODE":
            return .failed(.invalidOtp)
        case "INVALID_PHONE_VERIFICATION", "PHONE_VERIFICATION_MISMATCH":
            return .failed(.phoneNotVerified)
        case "INVALID_INPUT":
            let detail = apiError.body?.fieldErrors?.first?.reason ?? apiError.body?.message
            return .failed(.invalidInput, detail: detail)
        default:
            if apiError.kind == .network {
                return .failed(.network)
            }
            if apiError.status == 401 {
                return .failed(.invalidCredentials)
            }
            return .failed(.unknown)
        }
    }
}

/// Persists the signup role selection in `UserDefaults` under `"signupRoleHint"`.
struct UserDefaultsRoleStore: RoleStoring {
    static let storageKey = "signupRoleHint"
    private let suiteName: String?

    init(suiteName: String? = nil) {
        self.suiteName = suiteName
    }

    private var defaults: UserDefaults {
        suiteName.flatMap(UserDefaults.init(suiteName:)) ?? .standard
    }

    func loadSavedRole() async throws -> AccountRole? {
        defaults.string(forKey: Self.storageKey).flatMap(AccountRole.init(rawValue:))
    }

    func saveRole(_ role: AccountRole) async throws {
        defaults.set(role.rawValue, forKey: Self.storageKey)
    }
}
