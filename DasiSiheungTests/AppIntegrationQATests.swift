import XCTest
@testable import DasiSiheung

private struct QAReply: Sendable {
    var status: Int = 200
    var json: String
    var networkError: URLError.Code?
}

private final class QAStubURLProtocol: URLProtocol {
    typealias Handler = @Sendable (URLRequest, Data?) async -> QAReply

    private static let lock = NSLock()
    private static var handlers: [String: Handler] = [:]
    private var delivery: Task<Void, Never>?

    static func register(host: String, handler: Handler?) {
        lock.withLock {
            handlers[host] = handler
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let currentRequest = request
        let url = currentRequest.url!
        let host = url.host ?? ""
        let bodyData = Self.readBody(from: currentRequest)
        let handler = Self.lock.withLock { Self.handlers[host] }

        delivery = Task {
            guard let handler else {
                client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
                return
            }
            let reply = await handler(currentRequest, bodyData)
            if Task.isCancelled { return }
            if let networkError = reply.networkError {
                client?.urlProtocol(self, didFailWithError: URLError(networkError))
                return
            }
            let response = HTTPURLResponse(
                url: url,
                statusCode: reply.status,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(reply.json.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {
        delivery?.cancel()
    }

    private static func readBody(from request: URLRequest) -> Data? {
        if let body = request.httpBody {
            return body
        }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count > 0 {
                data.append(buffer, count: count)
            } else {
                break
            }
        }
        return data.isEmpty ? nil : data
    }
}

private actor CaptureBox<Value: Sendable> {
    private(set) var value: Value?
    func set(_ newValue: Value) {
        value = newValue
    }
}

private actor StubUnreadCountService: UnreadCountServicing {
    enum Step: Sendable {
        case count(Int)
        case failure
    }

    private var steps: [Step]
    private var index: Int = 0

    init(steps: [Step]) {
        self.steps = steps
    }

    func fetchUnreadCount() async throws -> Int {
        let current = steps[min(index, steps.count - 1)]
        index += 1
        switch current {
        case .count(let value):
            return value
        case .failure:
            throw URLError(.timedOut)
        }
    }
}

final class AppIntegrationQATests: XCTestCase {
    private let host = UUID().uuidString.lowercased() + ".qa.test"
    private let keychain = KeychainStore(service: "qa.test.\(UUID().uuidString)")
    private let suite = "qa.test.\(UUID().uuidString)"
    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    override func tearDownWithError() throws {
        QAStubURLProtocol.register(host: host, handler: nil)
        try keychain.clear()
        defaults.removePersistentDomain(forName: suite)
    }

    private func makeClient(_ handler: @escaping QAStubURLProtocol.Handler) -> APIClient {
        QAStubURLProtocol.register(host: host, handler: handler)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [QAStubURLProtocol.self]
        return APIClient(
            baseURL: URL(string: "https://\(host)")!,
            configuration: config,
            store: keychain,
            cleaner: AccountStateCleaner(defaults: defaults)
        )
    }

    // MARK: - LiveAuthService

    func testLiveAuthServiceIsNotDemo() {
        let service = LiveAuthService(client: makeClient { _, _ in QAReply(json: "{}") })
        XCTAssertFalse(service.isDemo)
    }

    func testLiveAuthServiceLoginSuccessMapsCreatorAndProviderRoles() async throws {
        let creatorClient = makeClient { _, _ in
            QAReply(json: """
            {"success":true,"data":{"tokenType":"Bearer","accessToken":"tok-creator","refreshToken":"ref-creator","member":{"id":101,"email":"c@test.com","name":"창작자","role":"USER"}}}
            """)
        }
        let creatorService = LiveAuthService(client: creatorClient)
        let creatorResult = try await creatorService.login(email: "c@test.com", password: "pw")
        XCTAssertEqual(creatorResult, .success(role: .creator))

        try keychain.clear()
        let providerClient = makeClient { _, _ in
            QAReply(json: """
            {"success":true,"data":{"tokenType":"Bearer","accessToken":"tok-provider","refreshToken":"ref-provider","member":{"id":202,"email":"p@test.com","name":"제공자","role":"PROVIDER"}}}
            """)
        }
        let providerService = LiveAuthService(client: providerClient)
        let providerResult = try await providerService.login(email: "p@test.com", password: "pw")
        XCTAssertEqual(providerResult, .success(role: .provider))
    }

    func testLiveAuthServiceLoginMapsServerAndNetworkErrors() async throws {
        let cases: [(code: String, fieldReason: String?, expected: AuthResult)] = [
            ("INVALID_CREDENTIALS", nil, .failed(.invalidCredentials)),
            ("ACCOUNT_SUSPENDED", nil, .failed(.suspended)),
            ("UNSUPPORTED_ACCOUNT", nil, .failed(.unsupportedAccount)),
            ("INVALID_INPUT", "이메일 형식이 올바르지 않습니다", .failed(.invalidInput, detail: "이메일 형식이 올바르지 않습니다")),
        ]

        for entry in cases {
            let fieldJSON: String
            if let fieldReason = entry.fieldReason {
                fieldJSON = #","fieldErrors":[{"field":"email","reason":"\#(fieldReason)"}]"#
            } else {
                fieldJSON = ""
            }
            let client = makeClient { _, _ in
                QAReply(
                    status: 400,
                    json: #"{"success":false,"error":{"code":"\#(entry.code)","message":"err"\#(fieldJSON)}}"#
                )
            }
            let service = LiveAuthService(client: client)
            let result = try await service.login(email: "u@test.com", password: "pw")
            XCTAssertEqual(result, entry.expected, "Failed for code \(entry.code)")
        }

        let networkClient = makeClient { _, _ in
            QAReply(json: "", networkError: .notConnectedToInternet)
        }
        let networkResult = try await LiveAuthService(client: networkClient).login(email: "u@test.com", password: "pw")
        XCTAssertEqual(networkResult, .failed(.network))
    }

    func testLiveAuthServiceSignupSerializesRoleAndMapsDuplicateEmail() async throws {
        let capturedRole = CaptureBox<String>()
        let client = makeClient { request, bodyData in
            if request.url?.path.hasSuffix("/auth/signup") == true,
               let bodyData,
               let json = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
               let role = json["role"] as? String {
                await capturedRole.set(role)
            }
            return QAReply(json: #"{"success":true,"data":{"id":99,"email":"new@test.com","name":"홍길동","role":"PROVIDER"}}"#)
        }
        let service = LiveAuthService(client: client)
        let ok = try await service.signup(
            role: .provider,
            email: "new@test.com",
            password: "Password1!",
            name: "홍길동",
            phone: "010-1234-5678",
            phoneVerificationToken: "verified-token"
        )
        XCTAssertEqual(ok, .success(role: .provider))
        let roleSent = await capturedRole.value
        XCTAssertEqual(roleSent, "PROVIDER")

        let dupClient = makeClient { _, _ in
            QAReply(status: 409, json: #"{"success":false,"error":{"code":"DUPLICATE_EMAIL","message":"dup"}}"#)
        }
        let dup = try await LiveAuthService(client: dupClient).signup(
            role: .creator,
            email: "dup@test.com",
            password: "Password1!",
            name: "홍길동",
            phone: "010-1234-5678",
            phoneVerificationToken: "verified-token"
        )
        XCTAssertEqual(dup, .failed(.duplicateEmail))
    }

    func testLiveAuthServicePhoneOtpPathsBodiesAndErrors() async throws {
        struct Sent: Equatable, Sendable {
            let method: String
            let path: String
            let body: [String: String]
        }
        let captured = CaptureBox<[Sent]>()
        let client = makeClient { request, bodyData in
            let path = request.url?.path ?? ""
            let body = bodyData.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] } ?? [:]
            let previous = await captured.value ?? []
            await captured.set(previous + [Sent(method: request.httpMethod ?? "", path: path, body: body)])
            if path.hasSuffix("/auth/phone/otp/verify") {
                return QAReply(json: #"{"success":true,"data":{"phoneVerificationToken":"tok-1","expiresIn":600}}"#)
            }
            if path.hasSuffix("/auth/signup") {
                return QAReply(json: #"{"success":true,"data":{"id":1,"email":"a@test.com","name":"홍길동","role":"USER"}}"#)
            }
            return QAReply(json: #"{"success":true,"data":{"phone":"01012345678","expiresIn":180}}"#)
        }
        let service = LiveAuthService(client: client)

        let sent = try await service.sendPhoneCode(phone: "01012345678")
        XCTAssertEqual(sent, .success())
        let verified = try await service.verifyPhoneCode(phone: "01012345678", code: "123456")
        XCTAssertEqual(verified, .verified(token: "tok-1"))
        _ = try await service.signup(
            role: .creator,
            email: "a@test.com",
            password: "Password1!",
            name: "홍길동",
            phone: "01012345678",
            phoneVerificationToken: "tok-1"
        )

        let requests = await captured.value ?? []
        XCTAssertEqual(requests.count, 3)
        XCTAssertEqual(requests.first, Sent(method: "POST", path: "/api/v1/auth/phone/otp", body: ["phone": "01012345678"]))
        XCTAssertEqual(
            requests.dropFirst().first,
            Sent(method: "POST", path: "/api/v1/auth/phone/otp/verify", body: ["phone": "01012345678", "code": "123456"])
        )
        XCTAssertEqual(requests.last?.path, "/api/v1/auth/signup")
        XCTAssertEqual(requests.last?.body["phoneVerificationToken"], "tok-1")
        XCTAssertEqual(requests.last?.body["phone"], "01012345678")

        for (code, expected) in [
            ("INVALID_OTP_CODE", AuthResult.failed(.invalidOtp)),
            ("INVALID_PHONE_VERIFICATION", .failed(.phoneNotVerified)),
            ("PHONE_VERIFICATION_MISMATCH", .failed(.phoneNotVerified)),
        ] {
            let failing = makeClient { _, _ in
                QAReply(status: 400, json: #"{"success":false,"error":{"code":"\#(code)","message":"x"}}"#)
            }
            let result = try await LiveAuthService(client: failing).verifyPhoneCode(phone: "01012345678", code: "000000")
            XCTAssertEqual(result, expected, code)
        }
    }

    // MARK: - UserDefaultsRoleStore

    func testUserDefaultsRoleStorePersistsUnderSignupRoleHint() async throws {
        let store = UserDefaultsRoleStore(suiteName: suite)
        let initial = try await store.loadSavedRole()
        XCTAssertNil(initial)

        try await store.saveRole(.provider)
        let afterSave = try await store.loadSavedRole()
        XCTAssertEqual(afterSave, .provider)
        XCTAssertEqual(defaults.string(forKey: "signupRoleHint"), AccountRole.provider.rawValue)

        try await store.saveRole(.creator)
        let afterUpdate = try await store.loadSavedRole()
        XCTAssertEqual(afterUpdate, .creator)
    }

    // MARK: - UnreadBadgeStore

    @MainActor
    func testUnreadBadgeStoreUpdatesClampsAndPreservesOnFailure() async {
        let service = StubUnreadCountService(steps: [.count(4), .failure, .count(-3), .count(9)])
        let store = UnreadBadgeStore(service: service)
        XCTAssertEqual(store.count, 0)

        await store.refresh()
        XCTAssertEqual(store.count, 4)

        await store.refresh()
        XCTAssertEqual(store.count, 4)

        await store.refresh()
        XCTAssertEqual(store.count, 0)

        await store.refresh()
        XCTAssertEqual(store.count, 9)
    }

    // MARK: - Live Production Cloudtype Schema Compatibility

    func testCloudtypeLivePayloadDecodingAndMicrosecondTimestamps() throws {
        let microsecondTimestamp = "2026-11-13T11:58:23.275434"
        XCTAssertNotNil(CommonFormatters.parseDateTime(microsecondTimestamp))

        let profileJSON = """
        {"success":true,"data":{"id":4,"email":"user4@demo.dasisiheung.com","name":"데모창작자4","phone":"010-4444-4444","role":"USER","status":"ACTIVE","createdAt":"\(microsecondTimestamp)","profileImageUrl":null}}
        """
        let profile = try HTTPTransport.decode(MyProfileDTO.self, data: Data(profileJSON.utf8), status: 200)
        XCTAssertEqual(profile.id, 4)
        XCTAssertEqual(profile.role, "USER")
        XCTAssertEqual(LiveAccountService.mapProfile(profile, roleFallback: .creator).joinedAt, "2026.11.13")

        let notificationJSON = """
        {"success":true,"data":{"push":true,"chat":true,"activity":true,"favoriteSpace":true,"marketing":false,"dndEnabled":false,"dndStartHour":22,"dndEndHour":8}}
        """
        let settings = try HTTPTransport.decode(NotificationSettingsBody.self, data: Data(notificationJSON.utf8), status: 200)
        XCTAssertTrue(settings.push)
        XCTAssertFalse(settings.marketing)

        let appsJSON = """
        {"success":true,"data":{"content":[{"id":15,"status":"CONFIRMED","spaceId":8,"spaceTitle":"정왕 공방","thumbnailUrl":null,"applicantName":"데모창작자4","activityType":"WORKSHOP","activityTitle":"도예 원데이","startDate":"2026-12-01","endDate":"2026-12-02","totalPrice":120000,"negotiationStatus":"AGREED","conversationId":3,"createdAt":"\(microsecondTimestamp)"}],"page":0,"size":20,"totalElements":1,"totalPages":1,"hasNext":false}}
        """
        let apps = try HTTPTransport.decode(Page<ApplicationSummaryDTO>.self, data: Data(appsJSON.utf8), status: 200)
        XCTAssertEqual(apps.content.first?.id, 15)
        XCTAssertEqual(apps.content.first?.conversationId, 3)

        let postsJSON = """
        {"success":true,"data":{"content":[{"id":21,"category":"SHARE","title":"도자기 도구 나눠요","author":{"id":4,"name":"데모창작자4","role":"USER"},"commentCount":2,"viewCount":14,"createdAt":"\(microsecondTimestamp)","thumbnailUrl":null,"contentPreview":"배곧 직거래 가능해요"}],"page":0,"size":20,"totalElements":1,"totalPages":1,"hasNext":false}}
        """
        let posts = try HTTPTransport.decode(Page<PostSummaryDTO>.self, data: Data(postsJSON.utf8), status: 200)
        XCTAssertEqual(posts.content.first?.category, "SHARE")

        let conversationsJSON = """
        {"success":true,"data":{"content":[{"id":3,"spaceId":8,"spaceTitle":"정왕 공방","spaceThumbnailUrl":null,"counterpart":{"id":10,"name":"공방사장님","role":"PROVIDER"},"lastMessagePreview":"안녕하세요","lastMessageAt":"\(microsecondTimestamp)","unreadCount":2,"myLastReadMessageId":10,"counterpartLastReadMessageId":9,"blockedByMe":false}],"page":0,"size":50,"totalElements":1,"totalPages":1,"hasNext":false}}
        """
        let conversations = try HTTPTransport.decode(Page<ConversationDTO>.self, data: Data(conversationsJSON.utf8), status: 200)
        XCTAssertEqual(conversations.content.first?.unreadCount, 2)
        XCTAssertEqual(conversations.content.first?.counterpart?.role, "PROVIDER")

        let faqsJSON = """
        {"success":true,"data":[{"id":1,"category":"UTILIZATION","question":"신청 취소는 언제까지 가능한가요?","answer":"이용일 하루 전까지 무료 취소할 수 있어요."}]}
        """
        let faqs = try HTTPTransport.decode([FaqResponse].self, data: Data(faqsJSON.utf8), status: 200)
        XCTAssertEqual(faqs.first?.id, 1)

        let unreadJSON = #"{"success":true,"data":{"count":7}}"#
        let unread = try HTTPTransport.decode(UnreadCountDTO.self, data: Data(unreadJSON.utf8), status: 200)
        XCTAssertEqual(unread.count, 7)
    }
}
