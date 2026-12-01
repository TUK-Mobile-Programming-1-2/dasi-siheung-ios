import Foundation
import Observation

enum ExploreSort: String, CaseIterable {
    case latest = "LATEST"
    case low = "PRICE_ASC"
    case high = "PRICE_DESC"
    case popular = "POPULAR"
    var label: String {
        switch self {
        case .latest: "최신순"
        case .low: "가격 낮은순"
        case .high: "가격 높은순"
        case .popular: "찜 많은순"
        }
    }
    func ordered(_ lhs: SpaceSummaryDTO, _ rhs: SpaceSummaryDTO) -> Bool {
        switch self {
        case .low where lhs.dailyPrice != rhs.dailyPrice: return lhs.dailyPrice < rhs.dailyPrice
        case .high where lhs.dailyPrice != rhs.dailyPrice: return lhs.dailyPrice > rhs.dailyPrice
        case .popular where lhs.favoriteCount != rhs.favoriteCount: return lhs.favoriteCount > rhs.favoriteCount
        default: return lhs.id > rhs.id
        }
    }
}

struct ExploreFilter: Equatable {
    var keyword = ""
    var regions: Set<ExploreRegion> = []
    var activities: Set<ExploreActivity> = []
    var facilities: Set<String> = []
    var negotiable = false
    var minPrice = 0
    var maxPrice: Int? = nil
    var period: RentalPeriod?
    var people: Int?
    var sort = ExploreSort.latest
    mutating func reset() { self = ExploreFilter(keyword: keyword) }
}

struct ExplorePage {
    var items: [SpaceSummaryDTO]
    var total: Int?
    var hasNext: Bool
}

struct ExploreAPI: Sendable {
    var client = APIClient.shared
    let owner: SessionSnapshot
    func send<T>(_ endpoint: Endpoint<T>) async throws -> T {
        try await client.send(endpoint, expected: owner)
    }
    func all<T>(id: KeyPath<T, Int64>, _ endpoint: (Int, Int) -> Endpoint<Page<T>>) async throws -> [T] {
        try await client.fetchAllPages(id: id, expected: owner, endpoint: endpoint)
    }
    func cancel(_ application: ApplicationDTO, today: Date = ExploreDate.today) async throws -> ApplicationDTO {
        switch application.stage(today: today) {
        case .confirmed:
            guard application.allowsReservationCancellation(today: today) else { throw ExploreFailure("제공자와 협의가 필요해요") }
        case .reviewing: break
        default: throw ExploreFailure("현재 취소할 수 없는 신청이에요")
        }
        return try await send(Endpoints.cancelApplication(id: application.id, body: CancelApplicationRequest()))
    }
    func search(_ filter: ExploreFilter, page: Int, size: Int) async throws -> ExplorePage {
        let regionCodes = filter.regions.map(\.rawValue).sorted()
        let activityCodes = filter.activities.map(\.rawValue).sorted()
        let regions: [String?] = regionCodes.isEmpty ? [nil] : regionCodes
        let activities: [String?] = activityCodes.isEmpty ? [nil] : activityCodes
        let period = filter.period.flatMap { $0.searchable() ? $0 : nil }
        return try await withThrowingTaskGroup(of: Page<SpaceSummaryDTO>.self) { group in
            for region in regions {
                for activity in activities {
                    group.addTask {
                        try await send(
                            Endpoints.spaces(
                                region: region, activityType: activity,
                                minPrice: filter.minPrice > 0 ? filter.minPrice : nil,
                                maxPrice: (filter.maxPrice ?? 0) > 0 ? filter.maxPrice : nil,
                                facilities: filter.facilities.sorted(),
                                keyword: filter.keyword.trimmed.isEmpty ? nil : filter.keyword.trimmed.limitedUTF16(50),
                                headcount: filter.people, negotiableOnly: filter.negotiable ? true : nil,
                                sort: filter.sort.rawValue,
                                page: page, size: size, startDate: period.map { ExploreDate.format($0.start) },
                                endDate: period.map { ExploreDate.format($0.end) }))
                    }
                }
            }
            var seen = Set<Int64>()
            var items: [SpaceSummaryDTO] = []
            var total = 0
            var hasNext = false
            for try await result in group {
                items += result.content.filter { seen.insert($0.id).inserted }
                total += Int(result.totalElements)
                hasNext = hasNext || result.hasNext
            }
            if regions.count * activities.count > 1 { items.sort(by: filter.sort.ordered) }
            let exact = activities.count == 1 ? total : (page == 0 && !hasNext ? items.count : nil)
            return ExplorePage(items: items, total: exact, hasNext: hasNext)
        }
    }
}

@MainActor @Observable
final class ExploreState {
    let api: ExploreAPI
    let router: AppState
    /// A navigation stack owned elsewhere (the chat tab); nil means the home stack on `router`.
    typealias RouteStack = (get: () -> [CreatorRoute], set: ([CreatorRoute]) -> Void)
    @ObservationIgnored private let navigationPath: RouteStack?
    var filter = ExploreFilter()
    var dates = RentalPeriod.weekend()
    var people = 1
    private(set) var recent: [String] = []
    var toast: String?
    var toastTone: DsToastTone = .success
    var toastID = UUID()
    private(set) var favorites: Set<Int64> = []
    private(set) var favoriteBusy: Set<Int64> = []
    init(api: ExploreAPI, router: AppState, navigationPath: RouteStack? = nil) {
        self.api = api
        self.router = router
        self.navigationPath = navigationPath
    }

    private var path: [CreatorRoute] {
        get { navigationPath?.get() ?? router.homePath }
        set {
            if let navigationPath { navigationPath.set(newValue) }
            else { router.homePath = newValue }
        }
    }
    func show(_ message: String, tone: DsToastTone = .success) {
        toast = message
        toastTone = tone
        toastID = UUID()
    }
    func push(_ route: CreatorRoute) {
        guard router.session == api.owner else { return }
        path.append(route)
    }
    func pop() {
        guard router.session == api.owner, !path.isEmpty else { return }
        path.removeLast()
    }
    func finishApplication(_ id: Int64, space: Int64) {
        guard router.session == api.owner, path.last == .apply(space) else { return }
        path = Array(path.dropLast()) + [.application(id)]
    }
    func setDates(_ value: RentalPeriod, today: Date = ExploreDate.today) {
        dates = value
        filter.period = value.searchable(today: today) ? value : nil
    }
    func clearDates() {
        filter.period = nil
    }
    func setPeople(_ value: Int) {
        let clamped = max(1, value)
        people = clamped
        filter.people = clamped
    }
    func clearPeople() {
        filter.people = nil
    }
    func refreshDates(today: Date = ExploreDate.today) {
        if dates.start < today { dates = .weekend(today: today) }
        if let range = filter.period, !range.searchable(today: today) {
            filter.period = nil
        }
    }
    func search(_ text: String) {
        let key = text.trimmed.limitedUTF16(50)
        filter.keyword = key
        guard !key.isEmpty else { return }
        recent.removeAll { $0 == key }
        recent.insert(key, at: 0)
        recent = Array(recent.prefix(10))
    }
    func forget(_ term: String) {
        recent.removeAll { $0 == term }
        show("최근 검색어를 지웠어요")
    }
    func clearRecentSearches() {
        recent.removeAll()
        show("최근 검색어를 지웠어요")
    }
    func replaceFavorites(_ ids: Set<Int64>) { favorites = ids }
    func setFavorite(_ id: Int64, _ value: Bool) {
        if value { favorites.insert(id) } else { favorites.remove(id) }
    }
    func cancel(_ application: ApplicationDTO, today: Date = ExploreDate.today) async throws -> ApplicationDTO {
        do {
            return try await api.cancel(application, today: today)
        } catch {
            show(
                error is ExploreFailure ? error.localizedDescription : "취소하지 못했어요. \(error.localizedDescription)",
                tone: .error
            )
            throw error
        }
    }
    func toggleFavorite(_ id: Int64) async {
        guard favoriteBusy.insert(id).inserted else { return }
        defer { favoriteBusy.remove(id) }
        do {
            let result = try await api.send(
                favorites.contains(id) ? Endpoints.unfavorite(id: id) : Endpoints.favorite(id: id))
            setFavorite(id, result.favorited)
            if result.favorited {
                show("찜한 공간에 추가했어요")
            }
        } catch { if !Task.isCancelled { show(error.localizedDescription, tone: .error) } }
    }
}

@MainActor @Observable
final class ExploreResults {
    private(set) var items: [SpaceSummaryDTO] = []
    private(set) var total: Int?
    private(set) var hasNext = true
    private(set) var loading = false
    private(set) var error: String?
    private var page = 0
    private var generation = 0

    func reset() {
        generation += 1
        items = []
        page = 0
        total = nil
        error = nil
        hasNext = true
        loading = false
    }
    func next(filter: ExploreFilter, fetch: (Int) async throws -> ExplorePage) async {
        guard hasNext && !loading else { return }
        let ticket = generation
        loading = true
        error = nil
        defer { if generation == ticket { loading = false } }
        do {
            var seen = Set(items.map(\.id))
            for attempt in 1...5 {
                let result = try await fetch(page)
                try Task.checkCancellation()
                guard ticket == generation else { return }
                let added = result.items.filter { seen.insert($0.id).inserted }
                if page == 0 { total = result.total }
                items += added
                if filter.regions.count > 1 || filter.activities.count > 1 { items.sort(by: filter.sort.ordered) }
                page += 1
                hasNext = result.hasNext
                if !hasNext { total = items.count }
                if !added.isEmpty || !hasNext { return }
                if attempt == 5 { hasNext = false }
            }
        } catch { if ticket == generation && !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
