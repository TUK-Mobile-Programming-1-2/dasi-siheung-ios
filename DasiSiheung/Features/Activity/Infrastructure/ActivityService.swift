import Foundation

/// 내 활동(신청 내역·찜한 공간·내 후기) 서비스 계약.
protocol ActivityServiceProtocol: Sendable {
    func myApplications() async throws -> [ActivityApplication]
    func application(id: String) async throws -> ActivityApplication?
    func myFavorites() async throws -> [ActivityFavoriteSpace]
    func unfavorite(spaceId: String) async throws
    func similarSuggestion(for favorites: [ActivityFavoriteSpace]) async throws -> ActivitySimilarSuggestion?
    func myReviews() async throws -> [ActivityMyReview]
    func review(id: String) async throws -> ActivityMyReview?
    func submitReview(application: ActivityApplication, draft: ActivityReviewDraft) async throws -> ActivityMyReview
    func deleteReview(reviewId: String) async throws
    func recordedPhotoURLs(applicationId: String) async throws -> [URL]
}

/// 운영 백엔드와 연결되는 내 활동 서비스 구현.
final class LiveActivityService: ActivityServiceProtocol, @unchecked Sendable {
    private let client: APIClient
    private let todayProvider: @Sendable () -> Date

    init(
        client: APIClient = .shared,
        todayProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.client = client
        self.todayProvider = todayProvider
    }

    func myApplications() async throws -> [ActivityApplication] {
        let dtos = try await client.fetchAllPages(id: \ApplicationSummaryDTO.id) { page, size in
            Endpoints.myApplications(page: page, size: size)
        }
        let today = todayProvider()
        let order: [ActivityApplicationStatus] = [.reviewing, .confirmed, .completed, .autoClosed, .rejected]

        return dtos
            .map { mapSummary($0, today: today) }
            .filter { $0.status != .canceled }
            .sorted { lhs, rhs in
                let leftOrder = order.firstIndex(of: lhs.status) ?? order.count
                let rightOrder = order.firstIndex(of: rhs.status) ?? order.count
                if leftOrder != rightOrder {
                    return leftOrder < rightOrder
                }
                return (Int64(lhs.id) ?? 0) > (Int64(rhs.id) ?? 0)
            }
    }

    func application(id: String) async throws -> ActivityApplication? {
        guard let numericId = Int64(id) else { return nil }
        do {
            let dto = try await client.send(Endpoints.application(id: numericId))
            return mapDetail(dto, today: todayProvider())
        } catch let error as APIError where error.status == 404 || error.status == 403 {
            return nil
        }
    }

    func myFavorites() async throws -> [ActivityFavoriteSpace] {
        let session = await client.snapshot
        let summaries = try await client.fetchAllPages(
            id: \SpaceSummaryDTO.id, expected: session.identity == nil ? nil : session
        ) { page, size in
            Endpoints.myFavorites(page: page, size: size)
        }

        let owner = await client.snapshot
        if session.identity != nil, owner != session { throw APIError.unauthorized }
        let resolved: [(Int, ActivityFavoriteSpace)] = try await withThrowingTaskGroup(
            of: (Int, ActivityFavoriteSpace).self
        ) { group in
            for (index, summary) in summaries.enumerated() {
                group.addTask { [client] in
                    do {
                        let detail = try await client.send(Endpoints.space(id: summary.id), expected: owner)
                        let isPaused = detail.status != nil && detail.status != "PUBLISHED"
                        return (index, Self.mapFavorite(detail: detail, paused: isPaused))
                    } catch let error as APIError where error.status != 401 {
                        try Task.checkCancellation()
                        return (index, Self.mapFavorite(summary: summary, paused: Self.isSpaceUnavailableError(error)))
                    }
                }
            }
            var items: [(Int, ActivityFavoriteSpace)] = []
            items.reserveCapacity(summaries.count)
            for try await pair in group {
                items.append(pair)
            }
            return items
        }

        try Task.checkCancellation()
        guard await client.snapshot == owner else { throw APIError.unauthorized }
        return resolved.sorted { $0.0 < $1.0 }.map(\.1)
    }

    func unfavorite(spaceId: String) async throws {
        guard let numericId = Int64(spaceId) else { return }
        _ = try await client.send(Endpoints.unfavorite(id: numericId))
    }

    func similarSuggestion(for favorites: [ActivityFavoriteSpace]) async throws -> ActivitySimilarSuggestion? {
        let open = favorites.filter { !$0.paused }
        guard !open.isEmpty else { return nil }

        var seenRegions = Set<String>()
        var regionCodes: [String] = []
        for space in open {
            if let code = space.regionCode, seenRegions.insert(code).inserted {
                regionCodes.append(code)
            }
        }
        guard !regionCodes.isEmpty else { return nil }

        var counts: [String: Int] = [:]
        for code in open.flatMap(\.activityCodes) {
            counts[code, default: 0] += 1
        }
        guard let topActivityCode = counts.max(by: { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key > rhs.key
        })?.key else {
            return nil
        }

        let favoriteIds = Set(favorites.map(\.spaceId))
        var candidateIds = Set<Int64>()
        try await withThrowingTaskGroup(of: [SpaceSummaryDTO].self) { group in
            for regionCode in regionCodes {
                group.addTask { [client] in
                    let page = try await client.send(
                        Endpoints.spaces(
                            region: regionCode,
                            activityType: topActivityCode,
                            sort: "LATEST",
                            page: 0,
                            size: 100
                        )
                    )
                    return page.content
                }
            }
            for try await content in group {
                for item in content where !favoriteIds.contains(item.id) {
                    candidateIds.insert(item.id)
                }
            }
        }

        guard !candidateIds.isEmpty else { return nil }
        return ActivitySimilarSuggestion(
            regionLabels: regionCodes.map(Self.regionLabel),
            activityLabel: Self.activityLabel(for: topActivityCode) ?? topActivityCode,
            count: candidateIds.count,
            regionCodes: regionCodes,
            activityCode: topActivityCode
        )
    }

    func myReviews() async throws -> [ActivityMyReview] {
        let dtos = try await client.fetchAllPages(id: \ReviewDTO.id) { page, size in
            Endpoints.myReviews(page: page, size: size)
        }
        return dtos.map { mapReview($0, fallbackApplication: nil) }
    }

    func review(id: String) async throws -> ActivityMyReview? {
        let reviews = try await myReviews()
        return reviews.first { $0.id == id }
    }

    func submitReview(application: ActivityApplication, draft: ActivityReviewDraft) async throws -> ActivityMyReview {
        guard draft.canSubmit else {
            throw APIError(kind: .server, body: APIErrorBody(code: "INVALID_INPUT"))
        }
        let body = ReviewRequest(
            rating: draft.rating,
            content: draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        let dto: ReviewDTO
        if let reviewId = draft.reviewId, let numericReviewId = Int64(reviewId) {
            dto = try await client.send(Endpoints.editReview(id: numericReviewId, body: body))
        } else {
            guard let numericAppId = Int64(application.id) else {
                throw APIError(kind: .invalidResponse)
            }
            dto = try await client.send(Endpoints.writeReview(applicationId: numericAppId, body: body))
        }
        return mapReview(dto, fallbackApplication: application)
    }

    func deleteReview(reviewId: String) async throws {
        guard let numericId = Int64(reviewId) else {
            throw APIError(kind: .invalidResponse)
        }
        _ = try await client.send(Endpoints.deleteReview(id: numericId))
    }

    func recordedPhotoURLs(applicationId: String) async throws -> [URL] {
        guard let numericId = Int64(applicationId) else { return [] }
        let dtos = try await client.send(Endpoints.activityPhotos(id: numericId))
        return dtos.compactMap { CommonFormatters.resolveImageURL($0.url) }
    }

    // MARK: - Mappers

    private static func isSpaceUnavailableError(_ error: APIError) -> Bool {
        if error.status == 404 || error.status == 403 {
            return true
        }
        switch error.body?.code {
        case "SPACE_NOT_FOUND", "SPACE_PAUSED", "SPACE_NOT_AVAILABLE":
            return true
        default:
            return false
        }
    }

    private func mapSummary(_ dto: ApplicationSummaryDTO, today: Date) -> ActivityApplication {
        let cal = CommonFormatters.seoulCalendar
        let start = CommonFormatters.parseDate(dto.startDate) ?? cal.startOfDay(for: today)
        let end = CommonFormatters.parseDate(dto.endDate) ?? start
        let status = ActivityApplicationStatus.map(server: dto.status, endDate: end, today: today)
        let agreed = status == .confirmed || status == .completed
        let days = max(1, (cal.dateComponents([.day], from: start, to: end).day ?? 0) + 1)

        return ActivityApplication(
            id: String(dto.id),
            spaceId: String(dto.spaceId),
            spaceName: dto.spaceTitle,
            activitySummary: Self.activitySummary(type: dto.activityType, title: dto.activityTitle),
            startDate: start,
            endDate: end,
            days: days,
            proposedPrice: dto.totalPrice,
            finalPrice: agreed ? dto.totalPrice : nil,
            appliedAt: CommonFormatters.dotDate(dto.createdAt),
            conflictAt: nil,
            completedAt: status == .completed ? end : nil,
            status: status,
            negotiation: ActivityNegotiationStatus.map(server: dto.negotiationStatus),
            respondingSide: nil,
            thumbnailURL: CommonFormatters.resolveImageURL(dto.thumbnailUrl)
        )
    }

    private func mapDetail(_ dto: ApplicationDTO, today: Date) -> ActivityApplication {
        let cal = CommonFormatters.seoulCalendar
        let start = CommonFormatters.parseDate(dto.startDate) ?? cal.startOfDay(for: today)
        let end = CommonFormatters.parseDate(dto.endDate) ?? start
        let status = ActivityApplicationStatus.map(server: dto.status, endDate: end, today: today)
        let agreed = status == .confirmed || status == .completed
        let days = max(1, dto.days)
        let conflictDotDate = CommonFormatters.dotDate(dto.decidedAt)

        return ActivityApplication(
            id: String(dto.id),
            spaceId: dto.space.map { String($0.id) } ?? "",
            spaceName: dto.space?.title ?? "",
            activitySummary: Self.activitySummary(type: dto.activityType, title: dto.activityTitle),
            startDate: start,
            endDate: end,
            days: days,
            proposedPrice: dto.pendingOfferAmount ?? dto.totalPrice,
            finalPrice: agreed ? dto.totalPrice : nil,
            appliedAt: CommonFormatters.dotDate(dto.createdAt),
            conflictAt: (status == .autoClosed && !conflictDotDate.isEmpty) ? conflictDotDate : nil,
            completedAt: status == .completed ? end : nil,
            status: status,
            negotiation: ActivityNegotiationStatus.map(server: dto.negotiationStatus),
            respondingSide: dto.respondingSide,
            thumbnailURL: CommonFormatters.resolveImageURL(dto.space?.thumbnailUrl)
        )
    }

    private static func mapFavorite(detail: SpaceDetailDTO, paused: Bool) -> ActivityFavoriteSpace {
        let sortedPhotoURL = detail.photos
            .sorted { $0.sortOrder < $1.sortOrder }
            .compactMap { CommonFormatters.resolveImageURL($0.url) }
            .first
        let regionCode = detail.region ?? ExploreRegion.baegot.rawValue
        let area = Int(NSDecimalNumber(decimal: detail.areaSqm).doubleValue.rounded())
        return ActivityFavoriteSpace(
            id: String(detail.id),
            spaceId: detail.id,
            name: detail.title,
            regionCode: regionCode,
            regionLabel: regionLabel(regionCode),
            activityCodes: detail.activityTypes,
            areaSqm: area,
            capacity: detail.maxCapacity ?? 0,
            pricePerDay: detail.dailyPrice > 0 ? detail.dailyPrice : nil,
            thumbnailURL: sortedPhotoURL,
            paused: paused
        )
    }

    private static func mapFavorite(summary: SpaceSummaryDTO, paused: Bool) -> ActivityFavoriteSpace {
        let regionCode = summary.region ?? ExploreRegion.baegot.rawValue
        let area = Int(NSDecimalNumber(decimal: summary.areaSqm).doubleValue.rounded())
        return ActivityFavoriteSpace(
            id: String(summary.id),
            spaceId: summary.id,
            name: summary.title,
            regionCode: regionCode,
            regionLabel: regionLabel(regionCode),
            activityCodes: summary.activityTypes,
            areaSqm: area,
            capacity: summary.maxCapacity ?? 0,
            pricePerDay: summary.dailyPrice > 0 ? summary.dailyPrice : nil,
            thumbnailURL: CommonFormatters.resolveImageURL(summary.thumbnailUrl),
            paused: paused
        )
    }

    private func mapReview(_ dto: ReviewDTO, fallbackApplication: ActivityApplication?) -> ActivityMyReview {
        let cal = CommonFormatters.seoulCalendar
        let today = todayProvider()
        let start = CommonFormatters.parseDate(dto.startDate) ?? fallbackApplication?.startDate ?? cal.startOfDay(for: today)
        let end = CommonFormatters.parseDate(dto.endDate)
        let usedDays: Int = if let end {
            max(1, (cal.dateComponents([.day], from: start, to: end).day ?? 0) + 1)
        } else {
            fallbackApplication?.days ?? 1
        }

        let appId = dto.applicationId > 0 ? String(dto.applicationId) : (fallbackApplication?.id ?? "")
        let spaceId = dto.spaceId > 0 ? String(dto.spaceId) : (fallbackApplication?.spaceId ?? "")
        let spaceName = dto.spaceTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (fallbackApplication?.spaceName ?? "")
            : dto.spaceTitle
        let fallbackActivity = fallbackApplication?.activitySummary.components(separatedBy: " · ").first ?? ""
        let activityName = Self.activityLabel(for: dto.activityType) ?? fallbackActivity
        let writtenAt = CommonFormatters.parseDateTime(dto.createdAt)
            ?? CommonFormatters.parseDate(dto.createdAt)
            ?? cal.startOfDay(for: today)

        return ActivityMyReview(
            id: String(dto.id),
            applicationId: appId,
            spaceId: spaceId,
            spaceName: spaceName,
            activity: activityName,
            usedAt: start,
            usedDays: usedDays,
            rating: dto.rating,
            text: dto.content,
            photos: [],
            writtenAt: writtenAt
        )
    }

    private static func regionLabel(_ code: String) -> String {
        ExploreRegion(server: code).label
    }

    private static func activityLabel(for code: String?) -> String? {
        guard let code else { return nil }
        return ExploreActivity(rawValue: code)?.label
    }

    private static func activitySummary(type: String?, title: String) -> String {
        let parts = [activityLabel(for: type), title.trimmingCharacters(in: .whitespacesAndNewlines)]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }
}
