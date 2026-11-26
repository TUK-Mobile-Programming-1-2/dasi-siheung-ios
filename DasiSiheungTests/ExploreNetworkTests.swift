import SwiftUI
import XCTest

@testable import DasiSiheung

private actor ExploreRequests {
    private(set) var requests: [URLRequest] = []
    func record(_ request: URLRequest) { requests.append(request) }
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
        XCTAssertEqual(requests.filter { $0.url?.lastPathComponent == "read" }.count, 2)
        XCTAssertEqual(requests.filter { $0.url?.path == "/api/v1/spaces/42/conversations" }.count, 1)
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
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if items.contains(URLQueryItem(name: "sort", value: "POPULAR")) {
                XCTAssertTrue(items.contains(URLQueryItem(name: "size", value: "4")))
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
}
