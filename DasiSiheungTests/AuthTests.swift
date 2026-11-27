import XCTest
@testable import DasiSiheung

@MainActor
final class AuthTests: XCTestCase {
    private enum TestError: Error {
        case network
        case disk
    }

    private actor AsyncGate {
        private var isOpen = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        private var arrivalWaiters: [CheckedContinuation<Void, Never>] = []
        private var hasArrived = false

        func waitUntilEntered() async {
            if hasArrived { return }
            await withCheckedContinuation { continuation in
                arrivalWaiters.append(continuation)
            }
        }

        func awaitGate() async {
            hasArrived = true
            let arrivals = arrivalWaiters
            arrivalWaiters.removeAll()
            arrivals.forEach { $0.resume() }

            if isOpen { return }
            await withCheckedContinuation { continuation in
                waiters.append(continuation)
            }
        }

        func open() {
            isOpen = true
            let pending = waiters
            waiters.removeAll()
            pending.forEach { $0.resume() }
        }
    }

    private final class StubAuthService: AuthServicing, @unchecked Sendable {
        let isDemo: Bool
        var loginCalls = 0
        var signupCalls = 0
        var gate: AsyncGate?
        var nextError: Error?
        var nextResult: AuthResult = .unavailable

        var lastLoginEmail: String?
        var lastLoginPassword: String?
        var lastSignupRole: AccountRole?
        var lastSignupFields: [String]?

        init(isDemo: Bool = false, nextResult: AuthResult = .unavailable) {
            self.isDemo = isDemo
            self.nextResult = nextResult
        }

        func login(email: String, password: String) async throws -> AuthResult {
            loginCalls += 1
            lastLoginEmail = email
            lastLoginPassword = password
            if let gate {
                await gate.awaitGate()
            }
            if let error = nextError {
                nextError = nil
                throw error
            }
            return nextResult
        }

        func signup(
            role: AccountRole,
            email: String,
            password: String,
            name: String,
            phone: String
        ) async throws -> AuthResult {
            signupCalls += 1
            lastSignupRole = role
            lastSignupFields = [email, password, name, phone]
            if let gate {
                await gate.awaitGate()
            }
            if let error = nextError {
                nextError = nil
                throw error
            }
            return nextResult
        }
    }

    private final class StubRoleStore: RoleStoring, @unchecked Sendable {
        var saveCalls = 0
        var savedRoles: [AccountRole] = []
        var initialRole: AccountRole?
        var gate: AsyncGate?
        var nextError: Error?

        func loadSavedRole() async throws -> AccountRole? {
            initialRole
        }

        func saveRole(_ role: AccountRole) async throws {
            saveCalls += 1
            if let gate {
                await gate.awaitGate()
            }
            if let error = nextError {
                nextError = nil
                throw error
            }
            savedRoles.append(role)
        }
    }

    // MARK: - AuthValidation & PhoneHyphens

    func testEmailValidation() {
        XCTAssertTrue(AuthValidation.isEmail("creator@example.com"))
        XCTAssertTrue(AuthValidation.isEmail("user.name+tag@sub.domain.co.kr"))
        XCTAssertTrue(AuthValidation.isEmail("user@localhost"))

        let exact254 = String(repeating: "a", count: 242) + "@example.com"
        XCTAssertEqual(exact254.count, 254)
        XCTAssertTrue(AuthValidation.isEmail(exact254))

        let over254 = String(repeating: "a", count: 243) + "@example.com"
        XCTAssertEqual(over254.count, 255)
        XCTAssertFalse(AuthValidation.isEmail(over254))

        for invalid in ["", "bad", "a@", "@example.com", "a@.com", "a@example.", "a@b..c", "a b@example.com", "a\n@example.com"] {
            XCTAssertFalse(AuthValidation.isEmail(invalid), "Expected invalid email: \(invalid)")
        }
    }

    func testPasswordValidation() {
        XCTAssertTrue(AuthValidation.checkPassword("hello123").ok)
        XCTAssertTrue(AuthValidation.checkPassword("A1" + String(repeating: "x", count: 62)).ok)

        XCTAssertFalse(AuthValidation.checkPassword("short1").ok)
        XCTAssertFalse(AuthValidation.checkPassword("abcdefgh").ok)
        XCTAssertFalse(AuthValidation.checkPassword("12345678").ok)
        XCTAssertFalse(AuthValidation.checkPassword("A1" + String(repeating: "x", count: 63)).ok)
    }

    func testNameValidation() {
        XCTAssertTrue(AuthValidation.isName("김"))
        XCTAssertTrue(AuthValidation.isName(String(repeating: "가", count: 30)))

        XCTAssertFalse(AuthValidation.isName(""))
        XCTAssertFalse(AuthValidation.isName("   "))
        XCTAssertFalse(AuthValidation.isName(String(repeating: "가", count: 31)))
    }

    func testPhoneNormalizationAndFormatting() {
        for prefix in ["010", "011", "016", "017", "018", "019"] {
            XCTAssertEqual(AuthValidation.normalizePhone("\(prefix)12345678"), "\(prefix)12345678")
            XCTAssertEqual(AuthValidation.normalizePhone("\(prefix)-1234-5678"), "\(prefix)12345678")
            XCTAssertEqual(AuthValidation.normalizePhone("\(prefix)-123-4567"), "\(prefix)1234567")
        }

        XCTAssertNil(AuthValidation.normalizePhone("01212345678"))
        XCTAssertNil(AuthValidation.normalizePhone("0212345678"))
        XCTAssertNil(AuthValidation.normalizePhone("010123456"))

        XCTAssertEqual(AuthValidation.formatPhone(""), "")
        XCTAssertEqual(AuthValidation.formatPhone("010"), "010")
        XCTAssertEqual(AuthValidation.formatPhone("0101"), "010-1")
        XCTAssertEqual(AuthValidation.formatPhone("0101234"), "010-1234")
        XCTAssertEqual(AuthValidation.formatPhone("01012345"), "010-1234-5")
        XCTAssertEqual(AuthValidation.formatPhone("0111234567"), "011-123-4567")
        XCTAssertEqual(AuthValidation.formatPhone("01012345678"), "010-1234-5678")
    }

    // MARK: - EmailLoginModel

    func testLoginSubmitsOnceTrimsEmailAndKeepsPasswordVerbatim() async {
        let gate = AsyncGate()
        let auth = StubAuthService()
        auth.gate = gate
        let model = EmailLoginModel(authService: auth)

        let password = "  pw " + String(repeating: "x", count: 100)
        let email = "long-email-for-login@example.com"
        model.onEmail(" \(email) \n")
        model.onPassword(password)

        let inFlight = Task { await model.submit() }
        await gate.waitUntilEntered()
        await model.submit()
        model.onEmail("other@example.com")
        model.onPassword("changed")

        await gate.open()
        await inFlight.value

        XCTAssertEqual(auth.loginCalls, 1)
        XCTAssertEqual(auth.lastLoginEmail, email)
        XCTAssertEqual(auth.lastLoginPassword, password)
        XCTAssertEqual(model.email, email)
        XCTAssertEqual(model.message, AuthMessages.unavailable)
        XCTAssertFalse(model.isSubmitting)
    }

    func testLoginCapsTrimmedEmailAt254Chars() {
        let model = EmailLoginModel(authService: StubAuthService())
        model.onEmail("  " + String(repeating: "a", count: 260) + "  ")
        XCTAssertEqual(model.email.count, 254)
    }

    func testLoginSubmitsPasswordVerbatimAtAndAboveSignupLimit() async {
        for length in [64, 65, 66, 105, 10_000] {
            let auth = StubAuthService()
            let model = EmailLoginModel(authService: auth)
            let password = String(repeating: "p", count: length)
            model.onEmail("x@example.com")
            model.onPassword(password)
            await model.submit()
            XCTAssertEqual(auth.lastLoginPassword, password, "Failed for password length \(length)")
        }
    }

    func testLoginOnlyRequiresNonBlankFields() async {
        let auth = StubAuthService()
        let model = EmailLoginModel(authService: auth)

        model.onEmail(" ")
        model.onPassword(" ")
        await model.submit()

        XCTAssertEqual(auth.loginCalls, 0)
        XCTAssertNotNil(model.emailError)
        XCTAssertNotNil(model.passwordError)

        model.onEmail("server-validates-login")
        model.onPassword("x")
        await model.submit()

        XCTAssertEqual(auth.loginCalls, 1)
    }

    func testLoginFailureAndCancellationAllowRetry() async {
        let auth = StubAuthService()
        auth.nextError = TestError.network
        let model = EmailLoginModel(authService: auth)

        model.onEmail("x@example.com")
        model.onPassword("p")
        await model.submit()

        XCTAssertFalse(model.isSubmitting)
        XCTAssertEqual(model.message, AuthMessages.genericError)

        auth.nextError = CancellationError()
        await model.submit()

        XCTAssertFalse(model.isSubmitting)
        XCTAssertNil(model.message)

        await model.submit()

        XCTAssertEqual(auth.loginCalls, 3)
        XCTAssertEqual(model.message, AuthMessages.unavailable)
    }

    func testLoginSuccessClearsPasswordAndCallsOnAuthenticated() async {
        var authenticatedRole: AccountRole?
        let auth = StubAuthService(nextResult: .success(role: .provider))
        let model = EmailLoginModel(authService: auth) { role in
            authenticatedRole = role
        }

        model.onEmail("x@example.com")
        model.onPassword("secret123")
        await model.submit()

        XCTAssertEqual(model.password, "")
        XCTAssertNil(model.message)
        XCTAssertFalse(model.isSubmitting)
        XCTAssertEqual(authenticatedRole, .provider)
    }

    func testLoginServerFailuresMapToExactKoreanMessages() async {
        let cases: [(AuthResult, String)] = [
            (.failed(.invalidCredentials), "이메일 또는 비밀번호를 확인해 주세요"),
            (.failed(.duplicateEmail), "이미 가입된 이메일이에요"),
            (.failed(.suspended), "이용이 정지된 계정이에요"),
            (.failed(.unsupportedAccount), "이 앱에서 사용할 수 없는 계정이에요"),
            (.failed(.network), "네트워크 연결을 확인하고 다시 시도해 주세요"),
            (.failed(.invalidInput, detail: "서버 사유"), "서버 사유"),
            (.failed(.invalidInput, detail: nil), "입력한 내용을 확인해 주세요"),
            (.failed(.unknown), AuthMessages.genericError),
        ]

        for (result, expectedMessage) in cases {
            let model = EmailLoginModel(authService: StubAuthService(nextResult: result))
            model.onEmail("x@example.com")
            model.onPassword("secret123")
            await model.submit()

            XCTAssertEqual(model.message, expectedMessage)
            XCTAssertFalse(model.isSubmitting)
            XCTAssertEqual(model.password, "secret123")
        }
    }

    func testOnlyDemoServiceIsLabelledAsDemo() {
        XCTAssertTrue(EmailLoginModel(authService: MockAuthService(isDemo: true)).isDemo)
        XCTAssertFalse(EmailLoginModel(authService: MockAuthService(isDemo: false)).isDemo)
    }

    // MARK: - RoleSelectionModel

    func testRoleSelectionDefaultsToCreator() {
        let model = RoleSelectionModel(roleStore: InMemoryRoleStore())
        XCTAssertEqual(model.selectedRole, .creator)
    }

    func testRoleConfirmSavesOnceAndPublishesConfirmedRole() async {
        let gate = AsyncGate()
        let store = StubRoleStore()
        store.gate = gate
        let model = RoleSelectionModel(roleStore: store)

        let inFlight = Task { await model.confirm(.provider) }
        await gate.waitUntilEntered()
        await model.confirm(.provider)
        XCTAssertNil(model.confirmedRole)

        await gate.open()
        await inFlight.value

        await model.confirm(.creator)
        XCTAssertEqual(store.saveCalls, 1)
        XCTAssertEqual(model.confirmedRole, .provider)
    }

    func testRoleConsumedAllowsChooserToBeUsedAgain() async {
        let store = StubRoleStore()
        let model = RoleSelectionModel(roleStore: store)

        await model.confirm(.provider)
        model.consumed()
        XCTAssertNil(model.confirmedRole)

        await model.confirm(.creator)
        XCTAssertEqual(store.saveCalls, 2)
        XCTAssertEqual(model.confirmedRole, .creator)
    }

    func testRoleSaveFailureShowsErrorAndAllowsRetry() async {
        let store = StubRoleStore()
        store.nextError = TestError.disk
        let model = RoleSelectionModel(roleStore: store)

        await model.confirm(.creator)
        XCTAssertNil(model.confirmedRole)
        XCTAssertNotNil(model.error)

        await model.confirm(.creator)
        XCTAssertEqual(model.confirmedRole, .creator)
        XCTAssertNil(model.error)
    }

    func testRoleCancellationDoesNotLeaveScreenStuck() async {
        let store = StubRoleStore()
        store.nextError = CancellationError()
        let model = RoleSelectionModel(roleStore: store)

        await model.confirm(.creator)
        XCTAssertNil(model.confirmedRole)
        XCTAssertNil(model.error)

        await model.confirm(.creator)
        XCTAssertEqual(store.saveCalls, 2)
        XCTAssertEqual(model.confirmedRole, .creator)
    }

    // MARK: - SignupModel

    private func makeAccountReadySignupModel(authService: any AuthServicing) -> SignupModel {
        let model = SignupModel(authService: authService)
        model.toggleAll()
        model.next()
        model.onEmail(" creator-with-long-email@example.com ")
        model.onName("이름")
        model.onPhone("011-123-4567")
        model.onPassword("hello123")
        model.onConfirmPassword("hello123")
        return model
    }

    func testSignupStepProgressionAndRequiredTerms() {
        let model = SignupModel(authService: StubAuthService())
        XCTAssertEqual(SignupTerm.allCases.filter(\.isRequired).count, 4)
        XCTAssertEqual(SignupTerm.allCases.filter { !$0.isRequired }.count, 1)

        model.next()
        XCTAssertEqual(model.step, .terms)

        for term in SignupTerm.allCases where term.isRequired {
            model.toggle(term)
        }
        XCTAssertTrue(model.termsOk)
        XCTAssertFalse(model.allAgreed)

        model.next()
        XCTAssertEqual(model.step, .account)
        XCTAssertEqual(SignupStep.allCases, [.terms, .account, .done])

        model.toggleAll()
        XCTAssertTrue(model.allAgreed)
        model.toggleAll()
        XCTAssertTrue(model.agreed.isEmpty)
    }

    func testSignupInvalidFieldsAndMissingTermsCannotSubmit() async {
        let auth = StubAuthService()
        let mutators: [(SignupModel) -> Void] = [
            { $0.onEmail("bad") },
            { $0.onName(" ") },
            { $0.onPhone("01212345678") },
            { $0.onPassword("short1") },
            { $0.onConfirmPassword("different") },
        ]

        for mutate in mutators {
            let candidate = makeAccountReadySignupModel(authService: auth)
            mutate(candidate)
            XCTAssertFalse(candidate.canSubmit)
            await candidate.submit(role: .creator)
        }

        let unagreed = makeAccountReadySignupModel(authService: auth)
        unagreed.toggle(.privacy)
        XCTAssertFalse(unagreed.termsOk)
        await unagreed.submit(role: .creator)

        XCTAssertEqual(auth.signupCalls, 0)
    }

    func testSignupSubmitsOnceFreezesFieldsAndClearsPasswords() async {
        let gate = AsyncGate()
        let auth = StubAuthService()
        auth.gate = gate
        let model = makeAccountReadySignupModel(authService: auth)

        let inFlight = Task { await model.submit(role: .provider) }
        await gate.waitUntilEntered()
        await model.submit(role: .provider)

        model.onEmail("other@example.com")
        model.onPhone("01099998888")
        model.onName("other")
        model.onPassword("other123")
        model.onConfirmPassword("other123")
        XCTAssertTrue(model.back())
        XCTAssertEqual(model.step, .account)

        await gate.open()
        await inFlight.value

        XCTAssertEqual(auth.signupCalls, 1)
        XCTAssertEqual(auth.lastSignupRole, .provider)
        XCTAssertEqual(
            auth.lastSignupFields,
            ["creator-with-long-email@example.com", "hello123", "이름", "0111234567"]
        )
        XCTAssertEqual(model.step, .done)
        XCTAssertEqual(model.password, "")
        XCTAssertEqual(model.confirmPassword, "")
    }

    func testSignupNetworkFailureAndCancellationAllowRetry() async {
        let auth = StubAuthService()
        auth.nextError = TestError.network
        let model = makeAccountReadySignupModel(authService: auth)

        await model.submit(role: .creator)
        XCTAssertEqual(model.step, .account)
        XCTAssertEqual(model.message, AuthMessages.genericError)
        XCTAssertFalse(model.isSubmitting)

        auth.nextError = CancellationError()
        await model.submit(role: .creator)
        XCTAssertNil(model.message)
        XCTAssertFalse(model.isSubmitting)

        await model.submit(role: .creator)
        XCTAssertEqual(model.step, .done)
        XCTAssertEqual(auth.signupCalls, 3)
    }

    func testSignupSuccessAndDuplicateEmailFailureBehavior() async {
        let successModel = makeAccountReadySignupModel(
            authService: StubAuthService(isDemo: false, nextResult: .success())
        )
        await successModel.submit(role: .creator)
        XCTAssertEqual(successModel.step, .done)
        XCTAssertEqual(successModel.password, "")
        XCTAssertEqual(successModel.confirmPassword, "")
        XCTAssertFalse(successModel.isDemo)

        let duplicateModel = makeAccountReadySignupModel(
            authService: StubAuthService(nextResult: .failed(.duplicateEmail))
        )
        await duplicateModel.submit(role: .creator)
        XCTAssertEqual(duplicateModel.step, .account)
        XCTAssertEqual(duplicateModel.message, "이미 가입된 이메일이에요")
        XCTAssertEqual(duplicateModel.password, "hello123")
        XCTAssertFalse(duplicateModel.isSubmitting)
    }

    func testSignupBackToTermsClearsPasswordsAndPreservesAccountFields() {
        let model = makeAccountReadySignupModel(authService: StubAuthService())
        XCTAssertTrue(model.back())
        XCTAssertEqual(model.step, .terms)
        XCTAssertEqual(model.password, "")
        XCTAssertEqual(model.confirmPassword, "")
        XCTAssertEqual(model.email, "creator-with-long-email@example.com")
        XCTAssertEqual(model.name, "이름")
        XCTAssertEqual(model.phoneDigits, "0111234567")
        XCTAssertEqual(model.agreed, Set(SignupTerm.allCases))

        model.next()
        XCTAssertEqual(model.step, .account)
        XCTAssertFalse(model.canSubmit)
    }

    func testSignupRequestBackActions() async {
        let gate = AsyncGate()
        let auth = StubAuthService()
        auth.gate = gate

        let accountModel = makeAccountReadySignupModel(authService: StubAuthService())
        XCTAssertEqual(accountModel.requestBack(active: false), .ignore)
        XCTAssertEqual(accountModel.step, .account)
        XCTAssertEqual(accountModel.password, "hello123")

        XCTAssertEqual(accountModel.requestBack(active: true), .previousStep)
        XCTAssertEqual(accountModel.step, .terms)
        XCTAssertEqual(accountModel.password, "")
        XCTAssertEqual(accountModel.email, "creator-with-long-email@example.com")

        XCTAssertEqual(accountModel.requestBack(active: false), .ignore)
        XCTAssertEqual(accountModel.requestBack(active: true), .confirmExit)
        XCTAssertEqual(accountModel.step, .terms)

        let inFlightModel = makeAccountReadySignupModel(authService: auth)
        let inFlight = Task { await inFlightModel.submit(role: .creator) }
        await gate.waitUntilEntered()

        XCTAssertEqual(inFlightModel.requestBack(active: true), .ignore)
        XCTAssertEqual(inFlightModel.step, .account)

        await gate.open()
        await inFlight.value
        XCTAssertEqual(inFlightModel.requestBack(active: true), .finish)
    }

    func testResolvedSignupRoleNeverDefaultsUnknownToCreator() {
        XCTAssertNil(resolvedSignupRole(confirmed: nil, saved: nil))
        XCTAssertEqual(resolvedSignupRole(confirmed: nil, saved: .provider), .provider)
        XCTAssertEqual(resolvedSignupRole(confirmed: .provider, saved: .creator), .provider)
        XCTAssertEqual(resolvedSignupRole(confirmed: .creator, saved: .provider), .creator)
    }

    // MARK: - DemoAccounts

    #if DEBUG
    func testDemoAccountsCountsAndCaseInsensitiveLookup() {
        XCTAssertEqual(DemoAccounts.providers.count, 3)
        XCTAssertEqual(DemoAccounts.users.count, 4)
        XCTAssertEqual(DemoAccounts.all.count, 7)

        XCTAssertEqual(
            DemoAccounts.findByEmail("PROVIDER1@DEMO.DASISIHEUNG.COM")?.role,
            .provider
        )
        XCTAssertEqual(
            DemoAccounts.findByEmail("  user1@demo.dasisiheung.com ")?.name,
            "최팝업"
        )
        XCTAssertNil(DemoAccounts.findByEmail("unknown@example.com"))
    }
    #endif
}
