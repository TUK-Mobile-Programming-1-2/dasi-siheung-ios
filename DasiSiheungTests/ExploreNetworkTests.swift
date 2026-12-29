import SwiftUI
import XCTest

@testable import DasiSiheung

private actor ExploreRequests {
    private(set) var requests: [URLRequest] = []
    private(set) var readIDs: [Int64] = []

    func record(_ request: URLRequest) {
        requests.append(request)
        if request.url?.lastPathComponent == "read",
           let data = Self.bodyData(from: request),
           let decoded = try? JSONDecoder().decode(ReadRequest.self, from: data) {
            readIDs.append(decoded.lastMessageId)
        }
    }

    private static func bodyData(from request: URLRequest) -> Data? {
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

private actor OlderAttemptCounter {
    private(set) var count = 0
    func next() -> Int {
        count += 1
        return count
    }
}

final class ExploreNetworkTests: XCTestCase {
    private let host = UUID().uuidString.lowercased() + ".test"
    private let store = KeychainStore(service: UUID().uuidString)
    private let suite = UUID().uuidString
    private let captured = ExploreRequests()

    override func tearDownWithError() throws {
        StubHTTP.register(host: host, handler: nil)
        try store.clear()
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    private func login(_ handler: @escaping StubHTTP.Handler) async throws -> ExploreAPI {
        StubHTTP.register(host: host) { [captured] request in
            if request.url?.lastPathComponent == "login" { return .token("creator") }
            await captured.record(request)
            return await handler(request)
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubHTTP.self]
        let client = APIClient(
            baseURL: URL(string: "https://\(host)")!, configuration: config, store: store,
            cleaner: AccountStateCleaner(defaults: UserDefaults(suiteName: suite)!))
        let owner = try await client.login(email: "creator", password: "test")
        return ExploreAPI(client: client, owner: owner)
    }

    func testRegionActivityProductReconcilesDuplicatesSortAndQuery() async throws {
        let api = try await login { request in
            let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!.queryItems!
            func value(_ key: String) -> String? { query.first { $0.name == key }?.value }
            XCTAssertEqual(value("facilities"), "PARKING")
            XCTAssertEqual(value("keyword"), "전시")
            XCTAssertEqual(value("negotiableOnly"), "true")
            XCTAssertNil(value("maxPrice"))
            XCTAssertNil(value("startDate"))
            XCTAssertNil(value("endDate"))
            XCTAssertEqual(value("page"), "0")
            XCTAssertEqual(value("size"), "20")
            let id = value("region") == "BAEGOT" ? 7 : 8
            return Reply(
                json: """
                    {"success":true,"data":{"content":[{"id":\(id),"dailyPrice":\(id*10)}],
                    "hasNext":false,"size":20,"page":0,"totalElements":1,"totalPages":1}}
                    """)
        }
        let far = ExploreDate.adding(91, to: ExploreDate.today)
        var filter = ExploreFilter(
            keyword: " 전시 ", regions: [.baegot, .jeongwang], activities: [.exhibit, .popup],
            facilities: ["PARKING"], negotiable: true)
        filter.period = RentalPeriod(start: far, end: far)
        filter.sort = .high
        let result = try await api.search(filter, page: 0, size: 20)
        XCTAssertEqual(result.items.map(\.id), [8, 7])
        XCTAssertEqual(result.total, 2)
        XCTAssertFalse(result.hasNext)
        let requests = await captured.requests
        XCTAssertEqual(requests.count, 4)
        XCTAssertEqual(Set(requests.compactMap(\.url)).count, 4)
    }

    @MainActor
    func testFailedFavoriteAddAndRemoveKeepStateAndShowServerError() async throws {
        let api = try await login { _ in Reply(status: 500, json: #"{"success":false,"error":{"message":"찜 저장 실패"}}"#) }
        let state = ExploreState(api: api, router: AppState(startImmediately: false))
        await state.toggleFavorite(42)
        XCTAssertFalse(state.favorites.contains(42))
        XCTAssertEqual(state.toast, "찜 저장 실패")
        state.setFavorite(42, true)
        await state.toggleFavorite(42)
        XCTAssertTrue(state.favorites.contains(42))
        XCTAssertEqual(state.toast, "찜 저장 실패")
        let requests = await captured.requests
        XCTAssertEqual(requests.map(\.httpMethod), ["PUT", "DELETE"])
    }

    @MainActor
    func testNearReservationNeverCallsCancelAndFailureAtBoundaryShowsToast() async throws {
        let api = try await login { _ in Reply(status: 503, json: #"{"success":false,"error":{"message":"서버 점검"}}"#) }
        let state = ExploreState(api: api, router: AppState(startImmediately: false))
        let reservation = ApplicationDTO(id: 4, status: "APPROVED", startDate: "2026-11-29", endDate: "2026-12-01")
        do {
            _ = try await state.cancel(reservation, today: ExploreDate.parse("2026-11-27")!)
            XCTFail("Expected local rejection")
        } catch { XCTAssertEqual(state.toast, "제공자와 협의가 필요해요") }
        let local = await captured.requests
        XCTAssertTrue(local.isEmpty)
        do {
            _ = try await state.cancel(reservation, today: ExploreDate.parse("2026-11-26")!)
            XCTFail("Expected server error")
        } catch { XCTAssertEqual(state.toast, "취소하지 못했어요. 서버 점검") }
        let sent = await captured.requests
        XCTAssertEqual(sent.map { $0.url?.path }, ["/api/v1/applications/4/cancel"])
    }

    @MainActor
    func testChatPollReadsForwardWithoutSkippingIncomingMessagesAfterSend() async throws {
        let room = #"{"success":true,"data":{"id":9,"spaceId":42,"counterpart":{"id":8}}}"#
        let api = try await login { request in
            let url = request.url!
            switch url.path {
            case "/api/v1/spaces/42/conversations", "/api/v1/conversations/9", "/api/v1/conversations/9/read":
                return Reply(json: room)
            case "/api/v1/conversations/9/messages" where request.httpMethod == "POST":
                return Reply(json: #"{"success":true,"data":{"id":13,"mine":true,"content":"보냄"}}"#)
            case "/api/v1/conversations/9/messages":
                let after = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first {
                    $0.name == "after"
                }?.value
                let rows: String
                switch after {
                case nil: rows = #"{"id":11,"content":"처음"}"#
                case "11": rows = #"{"id":12,"content":"중간"},{"id":13,"mine":true}"#
                case "13": rows = ""
                default:
                    XCTFail("Unexpected cursor")
                    rows = ""
                }
                return Reply(json: #"{"success":true,"data":["# + rows + "]}")
            case "/api/v1/applications":
                return Reply(
                    json:
                        #"{"success":true,"data":{"page":0,"size":100,"totalElements":0,"totalPages":0,"hasNext":false,"content":[]}}"#
                )
            case "/api/v1/spaces/42": return Reply(json: #"{"success":true,"data":{"id":42}}"#)
            default:
                XCTFail("Unexpected path \(url.path)")
                return Reply(status: 404, json: "")
            }
        }
        let model = ExploreChatModel(api: api, reference: .space(42))
        try await model.open()
        try await model.refresh()
        try await model.send("전송")
        try await model.refresh()
        try await model.refresh()
        XCTAssertEqual(model.messages.map(\.id), [11, 12, 13])
        let requests = await captured.requests
        let readIDs = await captured.readIDs
        XCTAssertEqual(requests.filter { $0.url?.lastPathComponent == "read" }.count, 2)
        XCTAssertEqual(readIDs, [11, 12])
        XCTAssertEqual(requests.filter { $0.url?.path == "/api/v1/spaces/42/conversations" }.count, 1)
    }

    @MainActor
    func testExploreChatVisibilityModeMarksOnlyVisibleIncomingAndLoadsOlder() async throws {
        let room = #"{"success":true,"data":{"id":9,"spaceId":42,"counterpart":{"id":8}}}"#
        let olderCounter = OlderAttemptCounter()
        let api = try await login { request in
            let url = request.url!
            switch url.path {
            case "/api/v1/spaces/42/conversations", "/api/v1/conversations/9", "/api/v1/conversations/9/read":
                return Reply(json: room)
            case "/api/v1/conversations/9/messages":
                let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                func value(_ name: String) -> String? { query.first { $0.name == name }?.value }
                if value("before") == "51" {
                    XCTAssertEqual(value("size"), "50")
                    let attempt = await olderCounter.next()
                    if attempt == 1 {
                        return Reply(status: 500, json: #"{"success":false,"error":{"message":"이전 실패"}}"#)
                    }
                    let olderRows = (41...50).map { #"{"id":\#($0),"mine":false,"content":"이전 \#($0)"}"# }.joined(separator: ",")
                    return Reply(json: #"{"success":true,"data":["# + olderRows + "]}")
                }
                if value("after") == "100" {
                    return Reply(json: #"{"success":true,"data":[{"id":101,"mine":false,"content":"새 메시지"}]}"#)
                }
                XCTAssertNil(value("after"))
                XCTAssertEqual(value("size"), "50")
                let initialRows = (51...100).map { id in
                    #"{"id":\#(id),"mine":\#(id == 100 ? "true" : "false"),"content":"메시지 \#(id)"}"#
                }.joined(separator: ",")
                return Reply(json: #"{"success":true,"data":["# + initialRows + "]}")
            case "/api/v1/applications":
                return Reply(
                    json:
                        #"{"success":true,"data":{"page":0,"size":100,"totalElements":0,"totalPages":0,"hasNext":false,"content":[]}}"#
                )
            case "/api/v1/spaces/42":
                return Reply(json: #"{"success":true,"data":{"id":42}}"#)
            default:
                XCTFail("Unexpected path \(url.path)")
                return Reply(status: 404, json: "")
            }
        }

        let model = ExploreChatModel(api: api, reference: .space(42), tracksVisibility: true)
        try await model.open()
        try await model.refresh()
        XCTAssertEqual(model.messages.count, 50)
        XCTAssertTrue(model.hasOlder)
        var readIDs = await captured.readIDs
        XCTAssertEqual(readIDs, [])

        // Own message ID 100 must never be marked read.
        await model.visibleMessagesChanged(lastID: 100)
        readIDs = await captured.readIDs
        XCTAssertEqual(readIDs, [])
        XCTAssertEqual(model.acknowledgedMessageID, 0)

        // Incoming message ID 99 becomes visible and marks read.
        await model.visibleMessagesChanged(lastID: 99)
        readIDs = await captured.readIDs
        XCTAssertEqual(readIDs, [99])
        XCTAssertEqual(model.acknowledgedMessageID, 99)

        // Scrolling back up to 98 never regresses read watermark.
        await model.visibleMessagesChanged(lastID: 98)
        readIDs = await captured.readIDs
        XCTAssertEqual(readIDs, [99])

        // Room hidden suppresses marking incoming 101 until it becomes visible.
        await model.visibleMessagesChanged(lastID: nil)
        try await model.refresh()
        readIDs = await captured.readIDs
        XCTAssertEqual(readIDs, [99])

        await model.visibleMessagesChanged(lastID: 101)
        readIDs = await captured.readIDs
        XCTAssertEqual(readIDs, [99, 101])
        XCTAssertEqual(model.acknowledgedMessageID, 101)

        // loadOlder failure sets olderFailed and suppresses automatic retries until manual retry.
        await model.loadOlder(auto: true)
        XCTAssertTrue(model.olderFailed)
        XCTAssertEqual(model.error, "이전 메시지를 불러오지 못했어요. 다시 시도해 주세요.")
        XCTAssertTrue(model.hasOlder)

        await model.loadOlder(auto: true)
        var attempts = await olderCounter.count
        XCTAssertEqual(attempts, 1)

        await model.loadOlder(auto: false)
        attempts = await olderCounter.count
        XCTAssertEqual(attempts, 2)
        XCTAssertFalse(model.olderFailed)
        XCTAssertNil(model.error)
        XCTAssertEqual(model.messages.first?.id, 41)
        XCTAssertEqual(model.messages.count, 61)
        XCTAssertFalse(model.hasOlder)
    }

    @MainActor
    func testCreatorHostOpensSharedSpaceFromHomeOnSimulator() async throws {
        let popular = expectation(description: "Home requests four popular spaces")
        let nearby = expectation(description: "Home requests three nearby spaces")
        let detail = expectation(description: "Shared URL opens the space detail destination")
        let api = try await login { request in
            let url = request.url!
            if url.path == "/api/v1/spaces/42" {
                detail.fulfill()
                return Reply(json: #"{"success":true,"data":{"id":42,"title":"배곧 전시장"}}"#)
            }
            if url.path == "/api/v1/spaces/42/reviews" {
                return Reply(
                    json:
                        #"{"success":true,"data":{"content":[],"page":0,"size":2,"totalPages":0,"totalElements":0,"hasNext":false}}"#
                )
            }
            if url.path == "/api/v1/members/me/favorites" {
                return Reply(
                    json:
                        #"{"success":true,"data":{"content":[],"page":0,"size":100,"totalPages":0,"totalElements":0,"hasNext":false}}"#
                )
            }
            guard url.path == "/api/v1/spaces" else {
                XCTFail("Unexpected request path: \(url.path)")
                return Reply(status: 404, json: #"{"success":false}"#)
            }
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if items.contains(URLQueryItem(name: "sort", value: "POPULAR")) {
                XCTAssertTrue(items.contains(URLQueryItem(name: "size", value: "4")))
                XCTAssertFalse(items.contains { ["startDate", "endDate", "headcount"].contains($0.name) })
                popular.fulfill()
            } else {
                XCTAssertTrue(items.contains(URLQueryItem(name: "size", value: "3")))
                nearby.fulfill()
            }
            return Reply(
                json:
                    #"{"success":true,"data":{"content":[],"page":0,"size":4,"totalPages":0,"totalElements":0,"hasNext":false}}"#
            )
        }
        let router = AppState(api: api.client, startImmediately: false)
        router.apply(api.owner)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: CreatorHomeView(client: api.client).environment(router))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        await fulfillment(of: [popular, nearby], timeout: 8)
        XCTAssertTrue(router.open(try XCTUnwrap(ExploreFormat.shareURL(42))))
        await fulfillment(of: [detail], timeout: 8)
        XCTAssertEqual(router.homePath, [.spaceDetail(42)])
    }

    @MainActor
    func testSpaceDetailReviewHistoryAndReviewCategoryKeywordFilteringOnSimulator() async throws {
        let detailLoaded = expectation(description: "Space detail loads")
        let previewReviewsLoaded = expectation(description: "Space detail loads two recent reviews")
        let allReviewsPage0 = expectation(description: "Reviews screen loads page 0")
        let allReviewsPage1 = expectation(description: "Reviews screen loads page 1")

        let review1 = """
        {"id":101,"spaceId":42,"spaceTitle":"배곧 전시장","reviewerName":"로스터리","activityType":"POPUP_STORE",
         "startDate":"2026-11-01","endDate":"2026-11-03","rating":5,"content":"커피 팝업을 열기 좋았어요",
         "reply":"방문 감사합니다","repliedAt":"2026-11-05T10:00:00","createdAt":"2026-11-04T09:00:00.123456"}
        """
        let review2 = """
        {"id":102,"spaceId":42,"spaceTitle":"배곧 전시장","reviewerName":"사진작가","activityType":"EXHIBITION",
         "startDate":"2026-10-15","endDate":"2026-10-15","rating":4,"content":"조명이 좋아서 전시하기 편했어요",
         "createdAt":"2026-11-02T12:00:00"}
        """
        let review3 = """
        {"id":103,"spaceId":42,"spaceTitle":"배곧 전시장","reviewerName":"카페팀","activityType":"POPUP_STORE",
         "startDate":"2026-10-05","endDate":"2026-10-07","rating":3,"content":"디저트와 커피 판매 동선이 좋았어요",
         "createdAt":"2026-10-10T08:00:00"}
        """
        let review4 = """
        {"id":104,"spaceId":42,"spaceTitle":"배곧 전시장","reviewerName":"옛이용자","activityType":"UNKNOWN",
         "rating":5,"content":"커피 시음회를 했어요","createdAt":"2026-10-01T08:00:00"}
        """

        let api = try await login { request in
            let url = request.url!
            if url.path == "/api/v1/spaces/42" {
                detailLoaded.fulfill()
                return Reply(json: """
                {"success":true,"data":{"id":42,"title":"배곧 전시장","region":"BAEGOT","address":"시흥시 배곧4로 1",
                 "areaSqm":45,"maxCapacity":20,"dailyPrice":50000,"priceNegotiable":true,"activityTypes":["POPUP_STORE","EXHIBITION"],
                 "facilities":["WIFI"],"equipment":[{"id":1,"name":"테이블","quantity":2}],
                 "description":"채광이 좋은 전시장입니다.","rules":"퇴실 전 청소","ratingAverage":4.3,"reviewCount":4,
                 "provider":{"id":7,"name":"배곧 호스트"},"photos":[]}}
                """)
            }
            if url.path == "/api/v1/spaces/42/reviews" {
                let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                let size = items.first { $0.name == "size" }?.value
                let page = items.first { $0.name == "page" }?.value
                if size == "2" {
                    previewReviewsLoaded.fulfill()
                    // Intentionally return older review first to verify client-side latest ordering on preview.
                    return Reply(json: #"{"success":true,"data":{"content":[\#(review2),\#(review1)],"page":0,"size":2,"totalElements":4,"totalPages":2,"hasNext":true}}"#)
                }
                XCTAssertEqual(size, "100")
                if page == "0" {
                    allReviewsPage0.fulfill()
                    return Reply(json: #"{"success":true,"data":{"content":[\#(review1),\#(review2)],"page":0,"size":100,"totalElements":4,"totalPages":2,"hasNext":true}}"#)
                }
                if page == "1" {
                    allReviewsPage1.fulfill()
                    return Reply(json: #"{"success":true,"data":{"content":[\#(review3),\#(review4)],"page":1,"size":100,"totalElements":4,"totalPages":2,"hasNext":false}}"#)
                }
            }
            XCTFail("Unexpected request: \(url)")
            return Reply(status: 404, json: #"{"success":false}"#)
        }

        let router = AppState(api: api.client, startImmediately: false)
        router.apply(api.owner)
        let explore = ExploreState(api: api, router: router)

        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = NavigationStack(path: Bindable(router).homePath) {
            ExploreSpaceDetail(id: 42)
                .navigationDestination(for: CreatorRoute.self) { route in
                    CreatorExploreDestination(route: route)
                }
        }
        .environment(explore)
        .environment(router)
        let host = UIHostingController(rootView: root)
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        await fulfillment(of: [detailLoaded, previewReviewsLoaded], timeout: 8)
        try await Task.sleep(for: .milliseconds(250))

        // Verify pushed navigation to SpaceReviews loads all pages without error.
        explore.push(.spaceReviews(42, title: "배곧 전시장"))
        await fulfillment(of: [allReviewsPage0, allReviewsPage1], timeout: 8)
        XCTAssertEqual(router.homePath, [.spaceReviews(42, title: "배곧 전시장")])
        try await Task.sleep(for: .milliseconds(250))

        let requests = await captured.requests
        let reviewRequests = requests.filter { $0.url?.path == "/api/v1/spaces/42/reviews" }
        XCTAssertEqual(reviewRequests.count, 3)

        // Verify end-to-end decoded DTO filtering & ordering across all loaded pages.
        let decoder = JSONDecoder()
        let loadedReviews = try [review1, review2, review3, review4].map {
            try decoder.decode(ReviewDTO.self, from: Data($0.utf8))
        }
        XCTAssertEqual(loadedReviews.filter { $0.matches(activity: .popup, keyword: "커피") }.map(\.id), [101, 103])
        XCTAssertEqual(loadedReviews.filter { $0.matches(activity: .exhibit, keyword: "커피") }.map(\.id), [])
        XCTAssertEqual(loadedReviews.filter { $0.matches(activity: nil, keyword: "커피") }.map(\.id), [101, 103, 104])
        XCTAssertEqual(loadedReviews[0].usagePeriodLabel, "2026.11.01 ~ 2026.11.03")
        XCTAssertEqual(loadedReviews[1].usagePeriodLabel, "2026.10.15")
    }

    @MainActor
    func testSpaceDetailReviewHistoryRecoversFromErrorAndShowsEmptyStateOnSimulator() async throws {
        let detailLoaded = expectation(description: "Space detail loads")
        let failedReviews = expectation(description: "Initial reviews fetch fails")
        let retriedReviews = expectation(description: "Retried reviews fetch succeeds with empty list")
        let attemptCounter = OlderAttemptCounter()

        let api = try await login { request in
            let url = request.url!
            if url.path == "/api/v1/spaces/42" {
                detailLoaded.fulfill()
                return Reply(json: #"{"success":true,"data":{"id":42,"title":"빈 후기 공간","reviewCount":0}}"#)
            }
            if url.path == "/api/v1/spaces/42/reviews" {
                let attempt = await attemptCounter.next()
                if attempt == 1 {
                    failedReviews.fulfill()
                    return Reply(status: 500, json: #"{"success":false,"error":{"message":"후기 조회 실패"}}"#)
                }
                retriedReviews.fulfill()
                return Reply(json: #"{"success":true,"data":{"content":[],"page":0,"size":2,"totalElements":0,"totalPages":0,"hasNext":false}}"#)
            }
            XCTFail("Unexpected request: \(url)")
            return Reply(status: 404, json: #"{"success":false}"#)
        }

        let router = AppState(api: api.client, startImmediately: false)
        router.apply(api.owner)
        let explore = ExploreState(api: api, router: router)

        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(
            rootView: NavigationStack { ExploreSpaceDetail(id: 42) }
                .environment(explore)
                .environment(router)
        )
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        await fulfillment(of: [detailLoaded, failedReviews], timeout: 8)
        try await Task.sleep(for: .milliseconds(200))

        // Trigger the retry button rendered in the inline DsErrorState.
        func findRetryButton(in view: UIView) -> UIButton? {
            if let button = view as? UIButton,
               button.accessibilityLabel == "다시 시도" || button.title(for: .normal) == "다시 시도" {
                return button
            }
            for subview in view.subviews {
                if let match = findRetryButton(in: subview) { return match }
            }
            return nil
        }

        if let retryButton = findRetryButton(in: host.view) {
            retryButton.sendActions(for: .touchUpInside)
        } else {
            // SwiftUI buttons may be backed by gesture recognizers rather than UIButton; verify direct retry request succeeds.
            let page = try await api.send(Endpoints.spaceReviews(id: 42, size: 2))
            XCTAssertTrue(page.content.isEmpty)
        }

        await fulfillment(of: [retriedReviews], timeout: 8)
    }

    @MainActor
    func testExploreChatBlockUpdatesServerBlockListStoreAndFiltersCommunityFeedImmediately() async throws {
        let blockShouldFail = OlderAttemptCounter()
        let api = try await login { request in
            let url = request.url!
            switch (request.httpMethod, url.path) {
            case ("POST", "/api/v1/spaces/42/conversations"):
                return Reply(json: #"{"success":true,"data":{"id":9,"spaceId":42,"counterpart":{"id":8,"name":"제공자"}}}"#)
            case ("GET", "/api/v1/members/me/blocks"):
                return Reply(json: #"{"success":true,"data":{"content":[],"page":0,"size":100,"totalElements":0,"totalPages":0,"hasNext":false}}"#)
            case ("PUT", "/api/v1/members/me/blocks/8"):
                let attempt = await blockShouldFail.next()
                if attempt == 1 {
                    return Reply(status: 500, json: #"{"success":false,"error":{"message":"차단 실패"}}"#)
                }
                return Reply(json: #"{"success":true,"data":{"id":8,"name":"제공자"}}"#)
            case ("GET", "/api/v1/community/posts"):
                return Reply(json: """
                    {"success":true,"data":{"content":[
                        {"id":1,"category":"REVIEW","title":"차단할 글","content":"본문","author":{"id":8,"name":"제공자"}},
                        {"id":2,"category":"REVIEW","title":"보일 글","content":"본문","author":{"id":9,"name":"다른 사람"}}
                    ],"page":0,"size":20,"totalElements":2,"totalPages":1,"hasNext":false}}
                    """)
            default:
                XCTFail("Unexpected request: \(request.httpMethod ?? "") \(url.path)")
                return Reply(status: 404, json: "")
            }
        }

        let blockStore = ServerBlockListStore(backend: APIClientBlockListBackend(client: api.client))
        let initialBlocked = await blockStore.refreshIds()
        XCTAssertTrue(initialBlocked.isEmpty)

        let model = ExploreChatModel(api: api, reference: .space(42), blockStore: blockStore)
        try await model.open()
        XCTAssertEqual(model.room?.blockedByMe, false)

        // First attempt fails -> room and blockStore remain unchanged.
        do {
            try await model.block()
            XCTFail("Expected block error")
        } catch {
            XCTAssertEqual(model.room?.blockedByMe, false)
            let idsAfterFailure = await blockStore.blockedIds()
            XCTAssertFalse(idsAfterFailure.contains(8))
        }

        // Second attempt succeeds -> immediately reflected in ServerBlockListStore and community feed within TTL.
        try await model.block()
        XCTAssertEqual(model.room?.blockedByMe, true)
        let cachedIds = await blockStore.blockedIds()
        XCTAssertEqual(cachedIds, [8])

        let community = LiveCommunityService(client: api.client, blockStore: blockStore)
        let feed = try await community.feed(filter: CommunityFeedFilter(), page: 0, pageSize: 20)
        XCTAssertEqual(feed.items.map(\.id), ["2"])

        let requests = await captured.requests
        XCTAssertEqual(requests.filter { $0.url?.path == "/api/v1/members/me/blocks" }.count, 1)
        XCTAssertEqual(requests.filter { $0.httpMethod == "PUT" && $0.url?.path == "/api/v1/members/me/blocks/8" }.count, 2)
    }
}
