import Security
import XCTest
@testable import DasiSiheung

struct Reply {
    var status = 200
    var json: String

    static func token(_ access: String, id: Int = 7, role: String = "USER") -> Reply {
        Reply(json: """
        {"success":true,"data":{"accessToken":"\(access)","refreshToken":"r-\(access)","member":{"id":\(id),"role":"\(role)"}}}
        """)
    }

    static let rejected = Reply(status: 401, json: "{}")
    static let empty = Reply(json: #"{"success":true,"data":null}"#)
    static let count = Reply(json: #"{"success":true,"data":{"count":5}}"#)
}

final class StubHTTP: URLProtocol {
    typealias Handler = @Sendable (URLRequest) async -> Reply
    private static let lock = NSLock()
    private static var handlers: [String: Handler] = [:]
    private var delivery: Task<Void, Never>?

    static func register(host: String, handler: Handler?) {
        lock.withLock { handlers[host] = handler }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let url = request.url!
        let handler = Self.lock.withLock { Self.handlers[url.host ?? ""] }
        delivery = Task {
            guard let handler else {
                client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
                return
            }
            let reply = await handler(request)
            if Task.isCancelled { return }
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: reply.status,
                                                                  httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(reply.json.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() { delivery?.cancel() }
}

private actor RequestCounts {
    var counts: [String: Int] = [:]
    func add(_ name: String) { counts[name, default: 0] += 1 }
}

private actor Gate {
    var opened = false
    var waiters: [CheckedContinuation<Void, Never>] = []
    func wait() async {
        if !opened { await withCheckedContinuation { waiters.append($0) } }
    }
    func open() {
        opened = true
        for waiter in waiters { waiter.resume() }
        waiters.removeAll()
    }
}

final class CoreSessionTests: XCTestCase {
    private let host = UUID().uuidString.lowercased() + ".test"
    private let store = KeychainStore(service: UUID().uuidString)
    private let suite = UUID().uuidString
    private let supportDirectory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private let urlCache = URLCache(memoryCapacity: 1024 * 1024, diskCapacity: 0, directory: nil)
    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    override func tearDownWithError() throws {
        StubHTTP.register(host: host, handler: nil)
        try store.clear()
        defaults.removePersistentDomain(forName: suite)
        urlCache.removeAllCachedResponses()
        if FileManager.default.fileExists(atPath: supportDirectory.path) {
            try FileManager.default.removeItem(at: supportDirectory)
        }
    }

    private func client(_ handler: @escaping StubHTTP.Handler) -> APIClient {
        StubHTTP.register(host: host, handler: handler)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubHTTP.self]
        return APIClient(
            baseURL: URL(string: "https://\(host)")!,
            configuration: config,
            store: store,
            cleaner: AccountStateCleaner(
                defaults: defaults,
                urlCache: urlCache,
                applicationSupportDirectory: supportDirectory
            )
        )
    }

    func testEnvelopeAndFieldErrors() throws {
        func decode(_ text: String, _ status: Int = 200) throws -> EmptyResponse {
            try HTTPTransport.decode(EmptyResponse.self, data: Data(text.utf8), status: status)
        }
        _ = try decode(#"{"success":true,"data":null}"#)
        for json in ["", "{}", #"{"success":true,"error":{}}"#, #"{"success":false}"#] {
            XCTAssertThrowsError(try decode(json)) { XCTAssertEqual(($0 as? APIError)?.kind, .invalidResponse) }
        }
        XCTAssertThrowsError(try decode("Bad gateway", 502)) { XCTAssertEqual(($0 as? APIError)?.kind, .http) }
        let failure = #"{"success":false,"error":{"code":"INVALID_INPUT","fieldErrors":[{"field":"name","reason":"이름 확인"}]}}"#
        for status in [200, 400] {
            XCTAssertThrowsError(try decode(failure, status)) {
                XCTAssertEqual(($0 as? APIError)?.kind, .server)
                XCTAssertEqual(($0 as? APIError)?.body?.fieldErrors?.first?.field, "name")
                XCTAssertEqual($0.localizedDescription, "이름 확인")
            }
        }
    }

    func testConcurrent401RotatesOnceAndReplaysEachReadOnce() async throws {
        let counters = RequestCounts()
        let api = client { request in
            let path = request.url!.lastPathComponent
            await counters.add(path)
            switch path {
            case "login": return .token("old")
            case "refresh":
                XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
                try? await Task.sleep(for: .milliseconds(100))
                return .token("new")
            default:
                return request.value(forHTTPHeaderField: "Authorization") == "Bearer new" ? .count : .rejected
            }
        }
        let before = try await api.login(email: "member", password: "password")
        async let first = api.send(Endpoints.unreadCount())
        async let second = api.send(Endpoints.unreadCount())
        let results = try await [first.count, second.count]
        XCTAssertEqual(results, [5, 5])
        let counts = await counters.counts
        XCTAssertEqual(counts["refresh"], 1)
        XCTAssertEqual(counts["unread-count"], 4)
        let after = await api.snapshot
        XCTAssertEqual(after, before)
        XCTAssertEqual(try store.read()?.accessToken, "new")
    }

    func testWriteReturnsOriginal401AndRevalidatesWithoutReplay() async throws {
        let finished = expectation(description: "background member verification")
        let counts = RequestCounts()
        let api = client { request in
            let path = request.url!.lastPathComponent
            await counts.add(path)
            switch path {
            case "login": return .token("old")
            case "refresh": return .token("new")
            case "me" where request.value(forHTTPHeaderField: "Authorization") == "Bearer new":
                finished.fulfill()
                return Reply(json: #"{"success":true,"data":{"id":7,"role":"USER","status":"ACTIVE"}}"#)
            default: return .rejected
            }
        }
        _ = try await api.login(email: "member", password: "pw")
        do {
            _ = try await api.send(Endpoints.favorite(id: 2))
            XCTFail("Expected 401")
        } catch let error as APIError { XCTAssertEqual(error.status, 401) }
        await fulfillment(of: [finished], timeout: 3)
        let calls = await counts.counts
        XCTAssertEqual(calls["favorite"], 1)
        XCTAssertEqual(calls["refresh"], 1)
    }

    func testMismatchExpiresSessionAndPreservesDraftUntilDifferentLogin() async throws {
        let api = client { request in
            switch request.url!.lastPathComponent {
            case "login": return .token("old")
            case "refresh": return .token("new", id: 8)
            case "logout": return .empty
            default: return .rejected
            }
        }
        _ = try await api.login(email: "member", password: "pw")
        let cachedRequest = URLRequest(url: URL(string: "https://\(host)/cached")!)
        let cachedResponse = CachedURLResponse(
            response: URLResponse(url: cachedRequest.url!, mimeType: "application/json", expectedContentLength: 2, textEncodingName: nil),
            data: Data("{}".utf8)
        )
        urlCache.storeCachedResponse(cachedResponse, for: cachedRequest)
        let draft = AccountStateCleaner.StoredDraft(savedAt: Date(), payload: Data())
        defaults.set(try JSONEncoder().encode(draft), forKey: "draft_7_123")
        let providerDraft = ProviderDraftFile(memberID: 7, baseDirectory: supportDirectory)
        try providerDraft.save(ProviderDraft())
        let inquiryStore = PendingInquiryStore(baseDirectory: supportDirectory, defaults: defaults)
        inquiryStore.save(
            PendingInquiryUpload(receipt: InquiryReceipt(id: 1, ownerId: 7), type: "계정", content: "문의", photosData: [Data([1, 2])]),
            for: 7
        )
        let stream = try await api.sessionChanges()
        var iterator = stream.makeAsyncIterator()
        let initial = await iterator.next()
        XCTAssertEqual(initial?.identity?.memberID, 7)
        do {
            _ = try await api.send(Endpoints.unreadCount())
            XCTFail("Expected mismatched identity to fail")
        } catch let error as APIError { XCTAssertEqual(error.kind, .invalidResponse) }
        let cleared = await api.snapshot
        XCTAssertNil(cleared.identity)
        XCTAssertEqual(cleared.end, .expired)
        XCTAssertNil(try store.read())
        XCTAssertNil(urlCache.cachedResponse(for: cachedRequest))
        XCTAssertNotNil(defaults.object(forKey: "draft_7_123"))
        XCTAssertNotNil(try providerDraft.load())
        XCTAssertTrue(FileManager.default.fileExists(atPath: inquiryStore.fileURL(for: 7).path))
        let event = await iterator.next()
        XCTAssertEqual(event, cleared)
        StubHTTP.register(host: host) { _ in .token("replacement", id: 8) }
        _ = try await api.login(email: "other", password: "pw")
        XCTAssertNil(defaults.object(forKey: "draft_7_123"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: AccountStateCleaner.StorageScope.providerDirectory(for: 7, in: supportDirectory).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: inquiryStore.directoryURL(for: 7).path))
    }

    func testTransientRefreshFailurePreservesStoredSession() async throws {
        let api = client { request in
            switch request.url!.lastPathComponent {
            case "login": return .token("old")
            case "refresh": return Reply(status: 503, json: "")
            default: return .rejected
            }
        }
        let signedIn = try await api.login(email: "user", password: "pw")
        do {
            _ = try await api.send(Endpoints.unreadCount())
            XCTFail("Expected transient failure")
        } catch let error as APIError { XCTAssertEqual(error.status, 503) }
        let after = await api.snapshot
        XCTAssertEqual(after, signedIn)
        XCTAssertEqual(try store.read()?.accessToken, "old")
    }

    func testAdminNeverInstallsSession() async throws {
        let revoked = expectation(description: "unused refresh revoked")
        let api = client { request in
            if request.url!.lastPathComponent == "logout" {
                revoked.fulfill()
                return .empty
            }
            return .token("admin", role: "ADMIN")
        }
        do {
            _ = try await api.login(email: "admin", password: "pw")
            XCTFail("Expected rejection")
        } catch let error as APIError { XCTAssertEqual(error.body?.code, "UNSUPPORTED_ACCOUNT") }
        XCTAssertNil(try store.read())
        await fulfillment(of: [revoked], timeout: 3)
    }

    func testLateSuccessCannotCrossAccountGeneration() async throws {
        let sent = expectation(description: "GET started")
        let gate = Gate()
        let api = client { request in
            switch request.url!.lastPathComponent {
            case "login": return .token("old")
            case "logout": return .empty
            default:
                sent.fulfill()
                await gate.wait()
                return .count
            }
        }
        _ = try await api.login(email: "first", password: "pw")
        let read = Task { try await api.send(Endpoints.unreadCount()) }
        await fulfillment(of: [sent], timeout: 3)
        _ = try await api.logout()
        await gate.open()
        do {
            _ = try await read.value
            XCTFail("Expected stale response to be discarded")
        } catch let error as APIError { XCTAssertEqual(error.status, 401) }
        XCTAssertNil(try store.read())
    }

    @MainActor
    func testSignupHintAndDeferredSpaceLinkAreIndependentOfSession() {
        var instant = ContinuousClock.now
        let router = AppState(defaults: defaults, now: { instant }, startImmediately: false)
        router.apply(SessionSnapshot(generation: 0, identity: nil, end: nil))
        router.selectRole(.provider)
        XCTAssertEqual(router.root, .auth(.emailLogin))
        router.beginSignup()
        router.selectRole(.provider)
        XCTAssertEqual(router.root, .auth(.signupTerms(.provider)))
        XCTAssertNil(router.selectedRole)
        router.returnToLogin()
        let link = URL(string: "dasi-siheung://space/42/?utm=x#copy")!
        XCTAssertTrue(router.open(link))
        instant += .seconds(599)
        let creator = SessionIdentity(memberID: 1, role: .creator)
        router.apply(SessionSnapshot(generation: 1, identity: creator, end: nil))
        XCTAssertEqual(router.root, .creator(creator))
        XCTAssertEqual(router.homePath, [.spaceDetail(42)])
        router.apply(SessionSnapshot(generation: 2, identity: nil, end: .expired))
        XCTAssertEqual(router.root, .auth(.emailLogin))
        XCTAssertEqual(router.notice, .expired)
        XCTAssertTrue(router.homePath.isEmpty)
        XCTAssertTrue(router.open(link))
        instant += .seconds(600)
        let provider = SessionIdentity(memberID: 2, role: .provider)
        router.apply(SessionSnapshot(generation: 3, identity: provider, end: nil))
        XCTAssertEqual(router.root, .provider(provider))
        XCTAssertNil(router.notice)
        XCTAssertTrue(router.open(link))
        XCTAssertEqual(router.notice, .providerSpaceLink)
        XCTAssertEqual(CreatorTab.allCases.count, 5)
        XCTAssertEqual(ProviderTab.allCases.count, 4)
        for path in ["01", "0", "-1", "%31", "1/2", "9223372036854775808", "12//"] {
            XCTAssertFalse(router.open(URL(string: "dasi-siheung://space/" + path)!))
        }
    }
}

extension CoreSessionTests {
    @MainActor
    func testColdStartRestoresProviderOfflineAndExpiredRefreshRoutesToLogin() async throws {
        let dto = try HTTPTransport.decode(TokenDTO.self, data: Data(Reply.token("saved", role: "PROVIDER").json.utf8), status: 200)
        try store.save(SessionCredentials(dto))
        let verified = expectation(description: "offline profile check")
        let api = client { request in
            switch request.url!.lastPathComponent {
            case "me":
                verified.fulfill()
                return Reply(status: 503, json: "")
            case "refresh": return Reply(status: 403, json: "{}")
            default: return .rejected
            }
        }
        let router = AppState(api: api, defaults: defaults)
        XCTAssertEqual(router.root, .splash)
        await fulfillment(of: [verified], timeout: 3)
        let deadline = ContinuousClock.now.advanced(by: .seconds(4))
        while router.root == .splash && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(router.root, .provider(SessionIdentity(memberID: 7, role: .provider)))
        do {
            _ = try await api.send(Endpoints.unreadCount())
            XCTFail("Expected refresh rejection")
        } catch let error as APIError { XCTAssertEqual(error.status, 403) }
        while router.notice == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(router.notice, .expired)
        XCTAssertEqual(router.root, .auth(.emailLogin))
        XCTAssertNil(try store.read())
    }

    func testPaginationMergesIDsAndStopsOnDuplicateOnlyPage() async throws {
        let counts = RequestCounts()
        let api = client { request in
            let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!
            let page = Int(query.first { $0.name == "page" }!.value!)!
            XCTAssertEqual(query.first { $0.name == "size" }?.value, "100")
            XCTAssertEqual(query.filter { $0.name == "facilities" }.map(\.value), ["WIFI", "PARKING"])
            XCTAssertEqual(query.first { $0.name == "keyword" }?.value, "A+B")
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            await counts.add("read")
            let items = page == 0 ? #"{"id":1}"# : #"{"id":1},{"id":2}"#
            return Reply(json: """
            {"success":true,"data":{"content":[\(items)],"page":\(page),"size":100,"totalElements":10,"totalPages":5,"hasNext":true}}
            """)
        }
        let rows = try await api.fetchAllPages(id: \SpaceSummaryDTO.id) { page, size in
            Endpoints.spaces(facilities: ["WIFI", "PARKING"], keyword: "A+B", page: page, size: size)
        }
        XCTAssertEqual(rows.map(\.id), [1, 2])
        let calls = await counts.counts
        XCTAssertEqual(calls["read"], 3)
    }

    func testMultipartFieldNamesFileValidationAndNilOmission() throws {
        let report = ReportRequest(targetType: "SPACE", targetId: 10, reason: "OTHER")
        let upload = try Multipart.report(report, photos: [])
        let body = try XCTUnwrap(String(data: upload.data, encoding: .utf8))
        XCTAssertTrue(body.contains("name=\"targetId\"\r\n\r\n10"))
        XCTAssertFalse(body.contains("name=\"detail\""))
        XCTAssertTrue(body.hasSuffix("--\(upload.boundary)--\r\n"))
        XCTAssertThrowsError(try Multipart.proof(Data("wrong".utf8)))
        let pdf = try Multipart.proof(Data("%PDF-1.4".utf8))
        XCTAssertTrue(String(decoding: pdf.data, as: UTF8.self).contains("filename=\"proof.pdf\""))
        XCTAssertThrowsError(try Multipart.photos([Data()], for: .profile))
        let request = UpdateProfileRequest(name: "example", phone: nil)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: String])
        XCTAssertEqual(fields, ["name": "example"])
    }

    func testLogoutAndWithdrawDeleteProviderDraftPendingInquiryFileAndLegacyUserDefaults() async throws {
        let api = client { request in
            switch request.url?.lastPathComponent {
            case "login": return .token("active", id: 7, role: "PROVIDER")
            case "logout", "me": return .empty
            default: return .empty
            }
        }
        let inquiryStore = PendingInquiryStore(baseDirectory: supportDirectory, defaults: defaults)
        let providerDraft = ProviderDraftFile(memberID: 7, baseDirectory: supportDirectory)
        let legacyKey = AccountStateCleaner.StorageScope.legacyInquiryKey(for: 7)

        func seedMember7Data() throws {
            let draft = AccountStateCleaner.StoredDraft(savedAt: Date(), payload: Data("creator-draft".utf8))
            defaults.set(try JSONEncoder().encode(draft), forKey: "draft_7_100")
            try providerDraft.save(ProviderDraft())
            try providerDraft.setPendingReply(true, id: 55)
            inquiryStore.save(
                PendingInquiryUpload(
                    receipt: InquiryReceipt(id: 19, ownerId: 7),
                    type: "계정",
                    content: "민감 문의",
                    photosData: [Data([0xFF, 0xD8, 0xFF])]
                ),
                for: 7
            )
            // Seed a legacy UserDefaults entry after save so we verify AccountStateCleaner removes both.
            defaults.set(Data("legacy-inquiry".utf8), forKey: legacyKey)
        }

        // 1. Logout removes all persisted local user data for member 7.
        _ = try await api.login(email: "provider", password: "pw")
        try seedMember7Data()
        XCTAssertTrue(FileManager.default.fileExists(atPath: providerDraft.url.path))
        XCTAssertTrue(providerDraft.hasPendingReply(55))
        XCTAssertTrue(FileManager.default.fileExists(atPath: inquiryStore.fileURL(for: 7).path))
        XCTAssertNotNil(defaults.data(forKey: legacyKey))

        _ = try await api.logout()
        XCTAssertNil(defaults.object(forKey: "draft_7_100"))
        XCTAssertNil(defaults.object(forKey: legacyKey))
        XCTAssertFalse(FileManager.default.fileExists(atPath: AccountStateCleaner.StorageScope.providerDirectory(for: 7, in: supportDirectory).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: inquiryStore.directoryURL(for: 7).path))

        // 2. Withdraw removes all persisted local user data for member 7.
        _ = try await api.login(email: "provider", password: "pw")
        try seedMember7Data()
        try await api.withdraw(password: "pw")
        XCTAssertNil(defaults.object(forKey: "draft_7_100"))
        XCTAssertNil(defaults.object(forKey: legacyKey))
        XCTAssertFalse(FileManager.default.fileExists(atPath: AccountStateCleaner.StorageScope.providerDirectory(for: 7, in: supportDirectory).path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: inquiryStore.directoryURL(for: 7).path))
    }

    @MainActor
    func testCorruptedKeychainJSONClearsEntryAndRecoversToLoggedOutState() async throws {
        func writeRawKeychainData(_ data: Data) throws {
            try store.clear()
            let query: [CFString: Any] = [
                kSecClass: kSecClassGenericPassword,
                kSecAttrService: store.service,
                kSecAttrAccount: "session",
                kSecAttrSynchronizable: false,
                kSecValueData: data
            ]
            XCTAssertEqual(SecItemAdd(query as CFDictionary, nil), errSecSuccess)
        }

        func rawKeychainExists() -> Bool {
            let query: [CFString: Any] = [
                kSecClass: kSecClassGenericPassword,
                kSecAttrService: store.service,
                kSecAttrAccount: "session",
                kSecAttrSynchronizable: false,
                kSecReturnData: true
            ]
            var item: CFTypeRef?
            return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess
        }

        // Malformed bytes
        try writeRawKeychainData(Data("not-valid-json".utf8))
        XCTAssertTrue(rawKeychainExists())
        XCTAssertNil(try store.read())
        XCTAssertFalse(rawKeychainExists())

        // Schema-mismatched JSON recovers via APIClient.sessionChanges() and AppState without startupError.
        try writeRawKeychainData(Data(#"{"legacySchema":true}"#.utf8))
        XCTAssertTrue(rawKeychainExists())
        let api = client { _ in .empty }
        let stream = try await api.sessionChanges()
        var iterator = stream.makeAsyncIterator()
        let snapshot = await iterator.next()
        XCTAssertEqual(snapshot, SessionSnapshot(generation: 0, identity: nil, end: nil))
        XCTAssertFalse(rawKeychainExists())

        // Re-seed corrupted JSON for cold-start AppState recovery check.
        try writeRawKeychainData(Data(#"{"identity":{"memberID":"wrong-type"}}"#.utf8))
        let coldAPI = client { _ in .empty }
        let router = AppState(api: coldAPI, defaults: defaults)
        let deadline = ContinuousClock.now.advanced(by: .seconds(4))
        while router.root == .splash && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(router.root, .auth(.emailLogin))
        XCTAssertFalse(rawKeychainExists())
    }
}
