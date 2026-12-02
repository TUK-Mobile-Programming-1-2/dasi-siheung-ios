import Foundation
import Observation

/// Role handed to signup: session-confirmed choice wins over a previously saved hint.
func resolvedSignupRole(confirmed: AccountRole?, saved: AccountRole?) -> AccountRole? {
    confirmed ?? saved
}

enum SignupTerm: String, CaseIterable, Identifiable, Hashable, Sendable {
    case service
    case privacy
    case age14
    case location
    case marketing

    var id: String { rawValue }

    var label: String {
        switch self {
        case .service: return "[필수] 서비스 이용약관"
        case .privacy: return "[필수] 개인정보 수집 및 이용"
        case .age14: return "[필수] 만 14세 이상이에요"
        case .location: return "[필수] 위치기반서비스 이용약관"
        case .marketing: return "[선택] 혜택 및 공간 이벤트 알림"
        }
    }

    var isRequired: Bool {
        switch self {
        case .service, .privacy, .age14, .location:
            return true
        case .marketing:
            return false
        }
    }

    var isViewable: Bool {
        switch self {
        case .service, .privacy, .location:
            return true
        case .age14, .marketing:
            return false
        }
    }

    var legalDocument: LegalDocument? {
        switch self {
        case .service: return .terms
        case .privacy: return .privacy
        case .location: return .location
        case .age14, .marketing: return nil
        }
    }

    var displayTitle: String {
        if label.hasPrefix("[필수] ") {
            return String(label.dropFirst("[필수] ".count))
        }
        if label.hasPrefix("[선택] ") {
            return String(label.dropFirst("[선택] ".count))
        }
        return label
    }
}

enum SignupStep: Int, CaseIterable, Sendable {
    case terms = 0
    case account = 1
    case done = 2

    var label: String {
        switch self {
        case .terms: return "약관 동의"
        case .account: return "계정 정보"
        case .done: return ""
        }
    }

    var stepNumber: Int { rawValue + 1 }
}

enum SignupBackAction: Equatable, Sendable {
    case ignore
    case previousStep
    case confirmExit
    case finish
}

@MainActor
@Observable
final class EmailLoginModel {
    private(set) var email: String
    private(set) var password: String = ""
    private(set) var emailError: String?
    private(set) var passwordError: String?
    private(set) var isSubmitting: Bool = false
    private(set) var message: String?
    let isDemo: Bool

    @ObservationIgnored private let authService: any AuthServicing
    @ObservationIgnored private let onAuthenticated: ((AccountRole) -> Void)?

    init(
        authService: any AuthServicing,
        initialEmail: String = "",
        onAuthenticated: ((AccountRole) -> Void)? = nil
    ) {
        self.authService = authService
        self.isDemo = authService.isDemo
        self.email = initialEmail
        self.onAuthenticated = onAuthenticated
    }

    func onEmail(_ value: String) {
        guard !isSubmitting else { return }
        email = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(254))
        emailError = nil
        message = nil
    }

    func onPassword(_ value: String) {
        guard !isSubmitting else { return }
        // Keep password verbatim without trimming or truncation.
        password = value
        passwordError = nil
        message = nil
    }

    func submit() async {
        guard !isSubmitting else { return }
        let emailBlank = email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let passwordBlank = password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if emailBlank || passwordBlank {
            emailError = emailBlank ? "이메일을 입력해 주세요" : nil
            passwordError = passwordBlank ? "비밀번호를 입력해 주세요" : nil
            return
        }

        isSubmitting = true
        message = nil

        do {
            let result = try await authService.login(email: email, password: password)
            switch result {
            case .success(let role):
                password = ""
                isSubmitting = false
                onAuthenticated?(role ?? .creator)
            case .failed, .unavailable:
                isSubmitting = false
                message = result.userMessage
            case .verified:
                isSubmitting = false
                message = AuthMessages.genericError
            }
        } catch is CancellationError {
            isSubmitting = false
            message = nil
        } catch {
            isSubmitting = false
            message = AuthMessages.genericError
        }
    }
}

@MainActor
@Observable
final class RoleSelectionModel {
    var selectedRole: AccountRole
    private(set) var error: String?
    private(set) var confirmedRole: AccountRole?
    private(set) var isSaving: Bool = false

    @ObservationIgnored private let roleStore: any RoleStoring

    init(roleStore: any RoleStoring, initialRole: AccountRole? = nil) {
        self.roleStore = roleStore
        self.selectedRole = initialRole ?? .creator
    }

    func confirm(_ role: AccountRole) async {
        guard !isSaving, confirmedRole == nil else { return }
        isSaving = true
        error = nil

        do {
            try await roleStore.saveRole(role)
            isSaving = false
            confirmedRole = role
        } catch is CancellationError {
            isSaving = false
            error = nil
        } catch {
            isSaving = false
            self.error = "선택을 저장하지 못했어요. 다시 시도해 주세요"
        }
    }

    func consumed() {
        confirmedRole = nil
    }
}

@MainActor
@Observable
final class SignupModel {
    private(set) var step: SignupStep = .terms
    private(set) var agreed: Set<SignupTerm> = []
    private(set) var viewingTerm: SignupTerm?
    private(set) var email: String = ""
    private(set) var name: String = ""
    private(set) var phoneDigits: String = ""
    // Signup SMS check: the code box shows once a code was sent; the token is for `verifiedPhone` only.
    private(set) var codeSent: Bool = false
    private(set) var code: String = ""
    private(set) var isPhoneBusy: Bool = false
    private(set) var verifiedPhone: String?
    private(set) var password: String = ""
    private(set) var confirmPassword: String = ""
    private(set) var isSubmitting: Bool = false
    private(set) var message: String?
    let isDemo: Bool

    @ObservationIgnored private let authService: any AuthServicing
    // Memory only: never persisted or logged.
    @ObservationIgnored private var phoneToken: String?

    var termsOk: Bool {
        SignupTerm.allCases.filter(\.isRequired).allSatisfy { agreed.contains($0) }
    }

    var allAgreed: Bool {
        agreed.count == SignupTerm.allCases.count
    }

    var passwordCheck: AuthValidation.PasswordCheck {
        AuthValidation.checkPassword(password)
    }

    var confirmMatches: Bool {
        !confirmPassword.isEmpty && confirmPassword == password
    }

    var phoneVerified: Bool {
        phoneToken != nil && verifiedPhone != nil && verifiedPhone == AuthValidation.normalizePhone(phoneDigits)
    }

    var canSubmit: Bool {
        AuthValidation.isEmail(email)
            && AuthValidation.isName(name)
            && AuthValidation.normalizePhone(phoneDigits) != nil
            && phoneVerified
            && passwordCheck.ok
            && confirmMatches
    }

    init(authService: any AuthServicing) {
        self.authService = authService
        self.isDemo = authService.isDemo
    }

    func onEmail(_ value: String) {
        guard !isSubmitting else { return }
        email = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(254))
        message = nil
    }

    func onName(_ value: String) {
        guard !isSubmitting else { return }
        // Keep max+1 characters so the over-length validation message remains visible.
        name = String(value.prefix(31))
        message = nil
    }

    // A new number drops the old code and verification: the server binds the token to one number.
    func onPhone(_ value: String) {
        guard !isSubmitting, !isPhoneBusy else { return }
        let digits = AuthValidation.digitsOnlyPhone(value)
        guard digits != phoneDigits else { return }
        phoneDigits = digits
        clearPhoneVerification()
        message = nil
    }

    func onCode(_ value: String) {
        guard !isSubmitting, !isPhoneBusy else { return }
        code = String(value.filter { $0 >= "0" && $0 <= "9" }.prefix(6))
        message = nil
    }

    func sendCode() async {
        guard !isPhoneBusy, !isSubmitting else { return }
        guard let phone = AuthValidation.normalizePhone(phoneDigits) else { return }

        isPhoneBusy = true
        message = nil

        do {
            let result = try await authService.sendPhoneCode(phone: phone)
            isPhoneBusy = false
            switch result {
            case .success:
                clearPhoneVerification()
                codeSent = true
            case .failed, .unavailable:
                message = result.userMessage
            case .verified:
                message = AuthMessages.genericError
            }
        } catch is CancellationError {
            isPhoneBusy = false
        } catch {
            isPhoneBusy = false
            message = AuthMessages.genericError
        }
    }

    func verifyCode() async {
        guard codeSent, AuthValidation.isOtp(code), !isPhoneBusy, !isSubmitting else { return }
        guard let phone = AuthValidation.normalizePhone(phoneDigits) else { return }

        isPhoneBusy = true
        message = nil

        do {
            let result = try await authService.verifyPhoneCode(phone: phone, code: code)
            isPhoneBusy = false
            switch result {
            case .verified(let token):
                verifiedPhone = phone
                phoneToken = token
                code = ""
            case .failed, .unavailable:
                message = result.userMessage
            case .success:
                message = AuthMessages.genericError
            }
        } catch is CancellationError {
            isPhoneBusy = false
        } catch {
            isPhoneBusy = false
            message = AuthMessages.genericError
        }
    }

    private func clearPhoneVerification() {
        codeSent = false
        code = ""
        verifiedPhone = nil
        phoneToken = nil
    }

    func onPassword(_ value: String) {
        guard !isSubmitting else { return }
        password = String(value.prefix(65))
        message = nil
    }

    func onConfirmPassword(_ value: String) {
        guard !isSubmitting else { return }
        confirmPassword = String(value.prefix(65))
        message = nil
    }

    func toggleAll() {
        guard !isSubmitting else { return }
        agreed = allAgreed ? [] : Set(SignupTerm.allCases)
    }

    func toggle(_ term: SignupTerm) {
        guard !isSubmitting else { return }
        if agreed.contains(term) {
            agreed.remove(term)
        } else {
            agreed.insert(term)
        }
    }

    func view(_ term: SignupTerm?) {
        viewingTerm = term
    }

    func next() {
        if step == .terms && termsOk {
            step = .account
        }
    }

    @discardableResult
    func back() -> Bool {
        if isSubmitting { return true }
        guard step == .account else { return false }
        step = .terms
        password = ""
        confirmPassword = ""
        message = nil
        return true
    }

    func requestBack(active: Bool) -> SignupBackAction {
        if !active || isSubmitting { return .ignore }
        switch step {
        case .account:
            _ = back()
            return .previousStep
        case .terms:
            return .confirmExit
        case .done:
            return .finish
        }
    }

    func submit(role: AccountRole) async {
        guard step == .account, !isSubmitting, termsOk, canSubmit else { return }
        guard let phone = AuthValidation.normalizePhone(phoneDigits), let token = phoneToken else { return }

        isSubmitting = true
        message = nil

        do {
            let result = try await authService.signup(
                role: role,
                email: email,
                password: password,
                name: name,
                phone: phone,
                phoneVerificationToken: token
            )
            switch result {
            case .success, .unavailable:
                step = .done
                isSubmitting = false
                password = ""
                confirmPassword = ""
            case .failed(let failure, _):
                isSubmitting = false
                message = result.userMessage
                // Expired or mismatched token: the number must be verified again.
                if failure == .phoneNotVerified {
                    clearPhoneVerification()
                }
            case .verified:
                isSubmitting = false
                message = AuthMessages.genericError
            }
        } catch is CancellationError {
            isSubmitting = false
            message = nil
        } catch {
            isSubmitting = false
            message = AuthMessages.genericError
        }
    }

    func reset() {
        step = .terms
        agreed = []
        viewingTerm = nil
        email = ""
        name = ""
        phoneDigits = ""
        clearPhoneVerification()
        isPhoneBusy = false
        password = ""
        confirmPassword = ""
        isSubmitting = false
        message = nil
    }
}
