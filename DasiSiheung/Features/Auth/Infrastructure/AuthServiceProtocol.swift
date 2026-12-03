import Foundation

enum AuthFailure: Equatable, Sendable {
    case invalidCredentials
    case duplicateEmail
    case suspended
    case invalidInput
    case unsupportedAccount
    case invalidOtp
    case phoneNotVerified
    case network
    case unknown
}

enum AuthMessages {
    #if DEBUG
    static let unavailable = "인증 서버가 아직 연결되지 않았어요. 개발용 화면이라 실제 로그인은 되지 않아요."
    static let demoAuthNotice = "개발용 화면이에요 · 실제 인증 서버와 연결되어 있지 않아요"
    #else
    static let unavailable = "인증 서버에 연결하지 못했어요. 잠시 후 다시 시도해 주세요."
    #endif
    static let genericError = "요청을 처리하지 못했어요. 잠시 후 다시 시도해 주세요"
    static let sessionExpired = "로그인이 만료되었어요. 다시 로그인해 주세요"
    static let accountWithdrawn = "탈퇴가 완료됐어요. 개인정보는 삭제되었고 이 계정으로는 다시 로그인할 수 없어요"
}

enum AuthResult: Equatable, Sendable {
    case success(role: AccountRole? = nil)
    /// Signup phone check passed: `token` goes into the signup request for the same number.
    case verified(token: String)
    case failed(AuthFailure, detail: String? = nil)
    case unavailable

    var userMessage: String? {
        switch self {
        case .success, .verified:
            return nil
        case .unavailable:
            return AuthMessages.unavailable
        case .failed(let failure, let detail):
            switch failure {
            case .invalidCredentials:
                return "이메일 또는 비밀번호를 확인해 주세요"
            case .duplicateEmail:
                return "이미 가입된 이메일이에요"
            case .suspended:
                return "이용이 정지된 계정이에요"
            case .invalidInput:
                return detail ?? "입력한 내용을 확인해 주세요"
            case .unsupportedAccount:
                return "이 앱에서 사용할 수 없는 계정이에요"
            case .invalidOtp:
                return "인증번호가 일치하지 않아요"
            case .phoneNotVerified:
                return "휴대폰 인증이 만료됐거나 번호가 달라요. 인증번호를 다시 받아 주세요"
            case .network:
                return "네트워크 연결을 확인하고 다시 시도해 주세요"
            case .unknown:
                return AuthMessages.genericError
            }
        }
    }
}

#if DEBUG
final class MockAuthService: AuthServicing, @unchecked Sendable {
    typealias LoginHandler = @Sendable (String, String) async throws -> AuthResult
    typealias SignupHandler = @Sendable (AccountRole, String, String, String, String, String) async throws -> AuthResult

    let isDemo: Bool
    private let loginHandler: LoginHandler
    private let signupHandler: SignupHandler

    init(
        isDemo: Bool = true,
        loginHandler: @escaping LoginHandler = { _, _ in .unavailable },
        signupHandler: @escaping SignupHandler = { _, _, _, _, _, _ in .unavailable }
    ) {
        self.isDemo = isDemo
        self.loginHandler = loginHandler
        self.signupHandler = signupHandler
    }

    func login(email: String, password: String) async throws -> AuthResult {
        try await loginHandler(email, password)
    }

    // The labelled preview accepts the backend's fixed demo code so the signup form can be walked through.
    func sendPhoneCode(phone: String) async throws -> AuthResult {
        .success()
    }

    func verifyPhoneCode(phone: String, code: String) async throws -> AuthResult {
        code == "123456" ? .verified(token: "demo") : .failed(.invalidOtp)
    }

    func signup(
        role: AccountRole,
        email: String,
        password: String,
        name: String,
        phone: String,
        phoneVerificationToken: String
    ) async throws -> AuthResult {
        try await signupHandler(role, email, password, name, phone, phoneVerificationToken)
    }
}
#endif

actor InMemoryRoleStore: RoleStoring {
    private var role: AccountRole?

    init(initialRole: AccountRole? = nil) {
        self.role = initialRole
    }

    func loadSavedRole() async throws -> AccountRole? {
        role
    }

    func saveRole(_ role: AccountRole) async throws {
        self.role = role
    }
}
