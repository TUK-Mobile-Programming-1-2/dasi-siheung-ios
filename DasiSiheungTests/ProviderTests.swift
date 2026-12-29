import SwiftUI
import XCTest
@testable import DasiSiheung

final class ProviderTests: XCTestCase {
    static func draft() -> ProviderDraft {
        var draft = ProviderDraft()
        draft.name = "배곧 전시장"
        draft.description = "전시에 사용할 공간이에요"
        draft.address = "경기도 시흥시 배곧동"
        draft.latitude = "37.3685"
        draft.longitude = "126.7270"
        draft.buildingUse = "ETC"
        draft.buildingUseEtc = "전시 공간"
        draft.area = "42.15"
        draft.activities = ["EXHIBITION"]
        draft.dailyPrice = "50000"
        draft.dates = ["2027-01-10"]
        return draft
    }

    func testExpiredPendingRequestsAreDisplayedAsClosed() throws {
        let today = try XCTUnwrap(ExploreDate.parse("2027-01-01"))
        XCTAssertEqual(ProviderRequestStatus.displayed("PENDING", startDate: "2026-12-31", today: today), .closed)
        XCTAssertEqual(ProviderRequestStatus.displayed("PENDING", startDate: "2027-01-01", today: today), .pending)
        XCTAssertEqual(ProviderRequestStatus.displayed("CLOSED", startDate: "2027-01-02", today: today), .closed)
        XCTAssertEqual(ProviderRequestStatus.displayed("APPROVED", startDate: "2026-12-31", today: today), .approved)
    }

    func testConfirmedCalendarPeriodIncludesBothDatesAcrossMonths() throws {
        var row = ApplicationSummaryDTO(id: 1, status: "APPROVED", startDate: "2026-12-31", endDate: "2027-01-02")
        let period = try XCTUnwrap(row.confirmedPeriod)
        XCTAssertTrue(period.contains(try XCTUnwrap(ExploreDate.parse("2026-12-31"))))
        XCTAssertTrue(period.contains(try XCTUnwrap(ExploreDate.parse("2027-01-02"))))
        XCTAssertFalse(period.contains(try XCTUnwrap(ExploreDate.parse("2027-01-03"))))
        row.status = "CANCELLED"
        XCTAssertNil(row.confirmedPeriod)
    }

    func testBasicLimitsOtherBuildingUseAndCapacity() throws {
        var draft = Self.draft()
        XCTAssertNil(draft.stepError(0))
        XCTAssertEqual(draft.request(includeDates: false)?.description, "[건축물 용도(기타): 전시 공간]\n전시에 사용할 공간이에요")
        draft.capacity = "1520"
        XCTAssertNotNil(draft.stepError(0))
        XCTAssertEqual(draft.capacity, "1520")
        draft.capacity = "500"
        XCTAssertNil(draft.stepError(0))
        draft.description = String(repeating: "가", count: 2000)
        XCTAssertEqual(draft.stepError(0), "공간 소개와 기타 건축물 용도를 합쳐 2000자까지 쓸 수 있어요")
        draft.buildingUse = "NEIGHBORHOOD_1"
        XCTAssertNil(draft.stepError(0))
        XCTAssertNil(draft.request(includeDates: false)?.buildingUseEtc)
        draft.name = String(repeating: "😀", count: 31)
        XCTAssertEqual(draft.stepError(0), "공간명은 60자까지 쓸 수 있어요")
    }

    func testCoordinateAndAreaGrammar() {
        for bad in ["NaN", "+1", "90.1", "1e-3", "30,3", "30\n", "30."] {
            XCTAssertNil(ProviderRules.coordinate(bad, limit: 90), bad)
        }
        XCTAssertEqual(ProviderRules.coordinate("-90", limit: 90), -90)
        XCTAssertEqual(ProviderRules.coordinate("0.00000001", limit: 180), 0.00000001)
        XCTAssertNotNil(ProviderRules.area("999999.99"))
        for bad in ["1000000", "0.99", "1,20", "1.234", "1e2"] {
            XCTAssertNil(ProviderRules.area(bad), bad)
        }
    }

    func testEquipmentRejectsDuplicateNamesAndLimits() {
        var draft = Self.draft()
        draft.equipment = [.init(name: " HDMI ", quantity: "1"), .init(name: "hdmi", quantity: "2")]
        XCTAssertEqual(draft.stepError(1), "같은 이름의 비품이 있어요. 수량으로 합쳐 주세요")
        draft.equipment[1].name = "의자"
        draft.equipment[1].quantity = "1000"
        XCTAssertNotNil(draft.stepError(1))
        draft.equipment[1].quantity = "999"
        XCTAssertNil(draft.stepError(1))
        draft.equipment += (0..<19).map { .init(name: "비품 \($0)", quantity: "1") }
        XCTAssertEqual(draft.stepError(1), "비품은 20줄까지 적을 수 있어요")
        draft.activities = []
        XCTAssertEqual(draft.stepError(1), "허용 활동을 한 개 이상 선택해 주세요")
    }

    func testAvailableDatesGroupAcrossMonthAndRejectOver366() throws {
        let ranges = ProviderRules.dateRanges(["2026-12-31", "2027-01-01", "2027-01-04", "2027-01-01", "2026-02-30"])
        XCTAssertEqual(ranges.map(ProviderRules.dateLabel), ["2026.12.31 ~ 2027.01.01", "2027.01.04"])
        let first = try XCTUnwrap(ExploreDate.parse("2027-01-01"))
        var draft = Self.draft()
        draft.dates = ProviderRules.dates(from: first, through: ExploreDate.adding(365, to: first))
        XCTAssertEqual(draft.dates.count, 366)
        XCTAssertNil(draft.stepError(2))
        draft.dates = ProviderRules.dates(from: first, through: ExploreDate.adding(370, to: first))
        XCTAssertEqual(draft.stepError(2), "이용 가능 날짜는 366일까지 고를 수 있어요")
        draft.dates = ["2027-01-01"]
        draft.dailyPrice = "10000001"
        XCTAssertEqual(draft.stepError(2), "기본 요금은 1일 10,000,000원까지 입력할 수 있어요")
    }

    func testProofMagicBytesLimitsAndRestoredAttachmentRequiresReselection() throws {
        for bytes in [Data("%PDF-1.7".utf8), Data([0xff, 0xd8, 0xff]), Data([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])] {
            XCTAssertNoThrow(try Multipart.proof(bytes))
        }
        XCTAssertThrowsError(try Multipart.proof(Data("test.pdf".utf8)))
        XCTAssertThrowsError(try Multipart.proof(Data(repeating: 0, count: 20 * 1024 * 1024 + 1))) {
            XCTAssertEqual(($0 as? APIError)?.body?.code, "FILE_TOO_LARGE")
        }
        XCTAssertThrowsError(try Multipart.photos([Data("%PDF-1.7".utf8)], for: .space))
        var draft = Self.draft()
        XCTAssertNotNil(draft.stepError(3))
        let file = ProviderDraft.Attachment(name: "증빙")
        draft.proof = file
        draft.proofType = "LEASE_CONTRACT"
        XCTAssertNil(draft.stepError(3, attached: [file.id]))
        XCTAssertEqual(draft.stepError(3), "증빙 파일을 다시 확인하거나 선택해 주세요")
        let restored = try JSONDecoder().decode(ProviderDraft.self, from: JSONEncoder().encode(draft))
        XCTAssertEqual(restored.proof?.id, file.id)
    }

    func testApprovalBlockingAndInclusiveOverlap() throws {
        let fixedToday = try XCTUnwrap(ExploreDate.parse("2026-11-20"))
        let expiredToday = try XCTUnwrap(ExploreDate.parse("2026-12-04"))
        var target = ApplicationDTO(id: 1, startDate: "2026-12-03", endDate: "2026-12-05")
        target.space = ApplicationSpaceDTO(id: 9)
        let booking = ApplicationSummaryDTO(id: 2, status: "APPROVED", spaceId: 9, applicantName: "신청인",
                                            startDate: "2026-12-01", endDate: "2026-12-03")
        let pending = ApplicationSummaryDTO(id: 3, spaceId: 9, startDate: "2026-12-01", endDate: "2026-12-06")
        XCTAssertEqual(ProviderRules.overlap(target, booking), "부분 겹침")
        XCTAssertEqual(ProviderRules.overlap(target, pending), "전체 겹침")
        XCTAssertNil(ProviderRules.approvalError(target, requests: [pending], blocked: false, today: fixedToday))
        XCTAssertEqual(ProviderRules.approvalError(target, requests: [], blocked: false, today: expiredToday), "이미 처리된 신청이에요")
        XCTAssertNotNil(ProviderRules.approvalError(target, requests: [booking], blocked: false, today: fixedToday))
        XCTAssertNotNil(ProviderRules.approvalError(target, requests: [], blocked: true, today: fixedToday))
        target.negotiationStatus = "UNKNOWN_CODE"
        XCTAssertNotNil(ProviderRules.approvalError(target, requests: [], blocked: false, today: fixedToday))
    }

    func testCounterOfferLimitAndServerTurn() throws {
        XCTAssertNil(ProviderRules.offerError("30000", ceiling: 30000))
        XCTAssertNotNil(ProviderRules.offerError("30001", ceiling: 30000))
        XCTAssertNotNil(ProviderRules.offerError("0", ceiling: 30000))
        XCTAssertNotNil(ProviderRules.offerError("1.5", ceiling: 30000))
        let fixedToday = try XCTUnwrap(ExploreDate.parse("2026-11-20"))
        let expiredToday = try XCTUnwrap(ExploreDate.parse("2026-12-02"))
        var request = ApplicationDTO(id: 1, startDate: "2026-12-01", endDate: "2026-12-01")
        request.listTotalPrice = 30000
        request.negotiationStatus = "WAITING_PROVIDER"
        request.respondingSide = "PROVIDER"
        request.pendingOfferAmount = 20000
        XCTAssertTrue(request.providerAnswersOffer(today: fixedToday))
        XCTAssertTrue(request.providerCanOffer(today: fixedToday))
        XCTAssertFalse(request.providerAnswersOffer(today: expiredToday))
        XCTAssertFalse(request.providerCanOffer(today: expiredToday))
        request.negotiationStatus = "WAITING_APPLICANT"
        XCTAssertFalse(request.providerAnswersOffer(today: fixedToday))
        XCTAssertFalse(request.providerCanOffer(today: fixedToday))
    }

    func testAccountStateCleanerExpiresDraftDeterministicallyWithInjectedNow() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let savedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let draft = AccountStateCleaner.StoredDraft(savedAt: savedAt, payload: Data("keep".utf8))
        let encoded = try JSONEncoder().encode(draft)
        let key = "draft_7_10"
        defaults.set(encoded, forKey: key)

        let justBeforeExpiry = AccountStateCleaner(
            defaults: defaults,
            now: { savedAt.addingTimeInterval(30 * 86400 - 1) }
        )
        justBeforeExpiry.transition(
            from: nil,
            to: SessionIdentity(memberID: 7, role: .creator),
            reason: nil
        )
        XCTAssertNotNil(defaults.data(forKey: key))

        let atExpiry = AccountStateCleaner(
            defaults: defaults,
            now: { savedAt.addingTimeInterval(30 * 86400) }
        )
        atExpiry.transition(
            from: nil,
            to: SessionIdentity(memberID: 7, role: .creator),
            reason: nil
        )
        XCTAssertNil(defaults.data(forKey: key))
    }
}

private actor ProviderRequestsLog {
    var paths: [String] = []

    func record(_ request: URLRequest) {
        paths.append("\(request.httpMethod ?? "") \(request.url?.path ?? "")")
    }
}

final class ProviderNetworkTests: XCTestCase {
    private let host = UUID().uuidString.lowercased() + ".test"
    private let store = KeychainStore(service: UUID().uuidString)
    private let suite = UUID().uuidString
    private let calls = ProviderRequestsLog()
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    override func tearDownWithError() throws {
        StubHTTP.register(host: host, handler: nil)
        try store.clear()
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
    }

    @MainActor
    private func provider(
        today: @escaping () -> Date = { ExploreDate.today },
        _ handler: @escaping StubHTTP.Handler
    ) async throws -> ProviderModel {
        StubHTTP.register(host: host) { [calls] request in
            if request.url?.lastPathComponent == "login" { return .token("provider", role: "PROVIDER") }
            await calls.record(request)
            return await handler(request)
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubHTTP.self]
        let client = APIClient(baseURL: URL(string: "https://\(host)")!, configuration: configuration,
                               store: store, cleaner: AccountStateCleaner(defaults: UserDefaults(suiteName: suite)!))
        let owner = try await client.login(email: "provider@example.test", password: "test")
        return ProviderModel(api: ExploreAPI(client: client, owner: owner), memberID: 7,
                             draftFile: ProviderDraftFile(url: folder.appending(path: "draft.json")),
                             today: today)
    }

    private static let space = Reply(json: """
        {"success":true,"data":{"id":42,"status":"PENDING_REVIEW","latitude":37.3685,"longitude":126.727,
        "dailyPrice":50000,"facilities":[],"activityTypes":["EXHIBITION"],"availableDates":["2027-01-12"],
        "photos":[],"proofs":[]}}
        """)
    private static let emptyPage = Reply(json: """
        {"success":true,"data":{"content":[],"page":0,"size":100,"totalElements":0,"totalPages":0,"hasNext":false}}
        """)

    @MainActor
    func testDateOnlyEditUsesDatesEndpointAndPersistsBeforeSending() async throws {
        let persisted = ProviderDraftFile(url: folder.appending(path: "draft.json"))
        let workspace = try await provider { request in
            guard request.httpMethod == "PUT" else { return Self.emptyPage }
            XCTAssertEqual(try? persisted.load()?.pendingWrite, .dates)
            XCTAssertEqual(request.url?.path, "/api/v1/provider/spaces/42/available-dates")
            return Self.space
        }
        let model = ProviderRegistrationModel(workspace: workspace)
        model.draft = ProviderTests.draft()
        model.draft.spaceID = 42
        model.draft.baseline = model.draft.request(includeDates: true)
        model.draft.dates = ["2027-01-12"]
        await model.submit()
        let writes = await calls.paths.filter { $0.hasPrefix("PUT") }
        XCTAssertEqual(writes, ["PUT /api/v1/provider/spaces/42/available-dates"])
        XCTAssertNil(try persisted.load())
        XCTAssertNil(model.error)
    }

    @MainActor
    func testUnknownCreateStaysOnDiskAndCannotReplayAfterRestore() async throws {
        let path = ProviderDraftFile(url: folder.appending(path: "draft.json"))
        let workspace = try await provider { request in
            guard request.httpMethod == "POST" else { return Self.emptyPage }
            XCTAssertEqual(try? path.load()?.pendingWrite, .create)
            return Reply(status: 503, json: "{}")
        }
        let model = ProviderRegistrationModel(workspace: workspace)
        model.draft = ProviderTests.draft()
        model.draft.proofType = "LEASE_CONTRACT"
        try model.setProof(name: "proof.pdf", bytes: Data("%PDF-1.7".utf8))
        await model.submit()
        XCTAssertTrue(model.draft.outcomeUnknown)

        let restored = ProviderRegistrationModel(workspace: workspace)
        await restored.open()
        XCTAssertTrue(restored.ready)
        XCTAssertEqual(workspace.step, 4)
        XCTAssertTrue(restored.draft.outcomeUnknown)
        await restored.submit()
        var creates = await calls.paths.filter { $0.hasPrefix("POST") }
        XCTAssertEqual(creates, ["POST /api/v1/provider/spaces"])
        await restored.resolve(applied: false)
        XCTAssertFalse(restored.draft.outcomeUnknown)
        XCTAssertNotNil(restored.draft.stepError(3))
        creates = await calls.paths.filter { $0.hasPrefix("POST") }
        XCTAssertEqual(creates.count, 1)
    }

    @MainActor
    func testAttachmentsFollowCreateAndConfirmedProofIsNotSentAgain() async throws {
        let path = ProviderDraftFile(url: folder.appending(path: "draft.json"))
        let workspace = try await provider { request in
            guard request.httpMethod == "POST" else { return Self.emptyPage }
            switch request.url?.path {
            case "/api/v1/provider/spaces":
                XCTAssertEqual(try? path.load()?.pendingWrite, .create)
                return Self.space
            case "/api/v1/provider/spaces/42/proofs":
                XCTAssertEqual(try? path.load()?.pendingWrite, .proof)
                return Reply(json: #"{"success":true,"data":{"id":1,"fileSize":8}}"#)
            case "/api/v1/provider/spaces/42/photos":
                let current = try? path.load()
                XCTAssertNil(current?.proof)
                if case .photo = current?.pendingWrite {} else { XCTFail("Expected pending photo journal") }
                return Reply(status: 422, json: #"{"success":false,"error":{"message":"사진을 다시 확인해 주세요"}}"#)
            default:
                XCTFail("Unexpected mutation")
                return .rejected
            }
        }
        let model = ProviderRegistrationModel(workspace: workspace)
        model.draft = ProviderTests.draft()
        model.draft.proofType = "LEASE_CONTRACT"
        try model.setProof(name: "proof.pdf", bytes: Data("%PDF-1.7".utf8))
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        try model.addPhotos([try XCTUnwrap(image.jpegData(compressionQuality: 0.8))])
        await model.submit()
        let saved = try XCTUnwrap(path.load())
        XCTAssertEqual(saved.spaceID, 42)
        XCTAssertNil(saved.proof)
        XCTAssertNil(saved.pendingWrite)
        XCTAssertEqual(saved.photos.count, 1)

        await model.submit()
        let posts = await calls.paths.filter { $0.hasPrefix("POST") }
        XCTAssertEqual(posts, [
            "POST /api/v1/provider/spaces", "POST /api/v1/provider/spaces/42/proofs",
            "POST /api/v1/provider/spaces/42/photos", "POST /api/v1/provider/spaces/42/photos"
        ])
    }

    @MainActor
    func testDecisionWithoutUsableResponseReadsAgainWithoutRetryingWrite() async throws {
        let fixedToday = try XCTUnwrap(ExploreDate.parse("2026-11-20"))
        let target = Reply(json: """
            {"success":true,"data":{"id":11,"status":"PENDING","startDate":"2026-12-01","endDate":"2026-12-03",
            "space":{"id":42,"title":"공간"},"applicant":{"id":12,"name":"신청인"}}}
            """)
        let workspace = try await provider(today: { fixedToday }) { request in
            let path = request.url?.path
            if path?.hasSuffix("/approve") == true { return Reply(status: 503, json: "{}") }
            if path == "/api/v1/applications/11" { return target }
            return Self.emptyPage
        }
        let model = ProviderRequestReviewModel(workspace: workspace, id: 11)
        await model.load()
        XCTAssertTrue(model.checksReady)
        await model.decide(Endpoints.approveApplication(id: 11), message: "신청을 승인했어요")
        let log = await calls.paths
        XCTAssertEqual(log.filter { $0 == "POST /api/v1/provider/applications/11/approve" }.count, 1)
        XCTAssertEqual(log.filter { $0 == "GET /api/v1/applications/11" }.count, 2)
        XCTAssertEqual(model.actionError, "처리 결과를 확인하지 못했어요. 목록을 확인해 주세요")
        XCTAssertEqual(model.request?.status, "PENDING")
    }

    @MainActor
    func testReviewModelTreatsExpiredPendingRequestAsClosedUsingInjectedClock() async throws {
        let fixedAfterStart = try XCTUnwrap(ExploreDate.parse("2026-12-05"))
        let target = Reply(json: """
            {"success":true,"data":{"id":11,"status":"PENDING","startDate":"2026-12-01","endDate":"2026-12-03",
            "space":{"id":42,"title":"공간"},"applicant":{"id":12,"name":"신청인"}}}
            """)
        let workspace = try await provider(today: { fixedAfterStart }) { request in
            if request.url?.path == "/api/v1/applications/11" { return target }
            return Self.emptyPage
        }
        let model = ProviderRequestReviewModel(workspace: workspace, id: 11)
        await model.load()
        XCTAssertFalse(model.checksReady)
        await model.decide(Endpoints.approveApplication(id: 11), message: "신청을 승인했어요")
        let log = await calls.paths
        XCTAssertTrue(log.filter { $0 == "POST /api/v1/provider/applications/11/approve" }.isEmpty)
    }

    @MainActor
    func testProviderWorkspaceOpensReviewAcrossRootTabsOnSimulator() async throws {
        let mounted = expectation(description: "Provider workspace rendered")
        let detail = expectation(description: "Review destination fetched the application")
        detail.assertForOverFulfill = false
        let workspace = try await provider { request in
            if request.url?.path == "/api/v1/applications/11" {
                detail.fulfill()
                return Reply(json: """
                    {"success":true,"data":{"id":11,"startDate":"2027-01-01","endDate":"2027-01-02","status":"APPROVED"}}
                    """)
            }
            return Self.emptyPage
        }
        let app = AppState(api: workspace.api.client, startImmediately: false)
        app.apply(workspace.api.owner)
        var displayed: ProviderModel?
        var tabs: Binding<ProviderTab>?
        let root = ProviderWorkspace(appState: app, client: workspace.api.client) { model, selection in
            TabView(selection: selection) {
                NavigationStack(path: Bindable(model).mySpaceStack) {
                    ProviderSpacesView(model: model) { _ in selection.wrappedValue = .requests }
                        .providerDestinations(model: model, appState: app)
                }
                .tabItem { Text("내 공간") }.tag(ProviderTab.mySpace)
                NavigationStack(path: Bindable(model).requestsStack) {
                    ReceivedRequestsView(model: model)
                        .providerDestinations(model: model, appState: app)
                }
                .tabItem { Text("받은 신청") }.tag(ProviderTab.requests)
            }
            .task {
                if displayed == nil {
                    displayed = model
                    tabs = selection
                    mounted.fulfill()
                }
            }
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        await fulfillment(of: [mounted], timeout: 4)
        let model = try XCTUnwrap(displayed)
        let selection = try XCTUnwrap(tabs)
        XCTAssertEqual(selection.wrappedValue, .mySpace)
        selection.wrappedValue = .requests
        XCTAssertEqual(app.providerTab, .requests)
        model.push(.review(11))
        selection.wrappedValue = .mySpace
        XCTAssertEqual(app.providerTab, .requests)
        await fulfillment(of: [detail], timeout: 5)
    }

    @MainActor
    func testProviderStackDeduplicatesAndBackStepsThroughRegistration() async throws {
        let workspace = try await provider { _ in Self.emptyPage }
        workspace.push(.spaceInfo(42))
        workspace.push(.spaceInfo(42))
        workspace.edit(nil)
        workspace.step = 3
        workspace.submitting = true
        workspace.back()
        XCTAssertEqual(workspace.step, 3)
        workspace.submitting = false
        workspace.back()
        XCTAssertEqual(workspace.step, 2)
        workspace.step = 0
        workspace.back()
        XCTAssertEqual(workspace.stack, [.spaceInfo(42)])
    }

    @MainActor
    func testProviderChatReportRoutesToProviderStackWithoutPollutingCreatorHomePath() async throws {
        let workspace = try await provider { _ in Self.emptyPage }
        let appState = AppState(api: workspace.api.client, startImmediately: false)
        appState.apply(workspace.api.owner)

        let target = CommonReportTarget(kind: CommonReportKinds.user, id: "99", title: "창작자")

        // From Received Requests -> Chat -> Report pushes onto requestsStack, not appState.homePath.
        workspace.activeTab = .requests
        workspace.push(.review(11))
        workspace.push(.chatApplication(11))
        let requestsChatExplore = workspace.makeChatExploreState(router: appState)
        requestsChatExplore.push(.report(target))

        XCTAssertEqual(workspace.requestsStack, [.review(11), .chatApplication(11), .report(target)])
        XCTAssertEqual(workspace.stack.last, .report(target))
        XCTAssertTrue(appState.homePath.isEmpty)

        // Popping returns to the chat route on requestsStack.
        requestsChatExplore.pop()
        XCTAssertEqual(workspace.requestsStack, [.review(11), .chatApplication(11)])

        // From My Space -> Chat -> Report pushes onto mySpaceStack, not appState.homePath.
        workspace.activeTab = .mySpace
        workspace.push(.chat(5))
        let mySpaceChatExplore = workspace.makeChatExploreState(router: appState)
        mySpaceChatExplore.push(.report(target))

        XCTAssertEqual(workspace.mySpaceStack, [.chat(5), .report(target)])
        XCTAssertTrue(appState.homePath.isEmpty)

        // Error toast tone is preserved on ProviderModel.
        workspace.show("메시지를 보내지 못했어요", tone: .error)
        XCTAssertEqual(workspace.toast, "메시지를 보내지 못했어요")
        XCTAssertEqual(workspace.toastTone, .error)
    }
}
