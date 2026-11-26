import Foundation

extension Endpoints {
    static func spaces(
        region: String? = nil,
        activityType: String? = nil,
        minPrice: Int? = nil,
        maxPrice: Int? = nil,
        facilities: [String]? = nil,
        keyword: String? = nil,
        headcount: Int? = nil,
        negotiableOnly: Bool? = nil,
        sort: String? = nil,
        page: Int = 0,
        size: Int = 20,
        startDate: String? = nil,
        endDate: String? = nil,
        purpose: String? = nil
    ) -> Endpoint<Page<SpaceSummaryDTO>> {
        var query = APIQuery()
        query.add("region", region)
        query.add("activityType", activityType)
        query.add("minPrice", minPrice)
        query.add("maxPrice", maxPrice)
        query.add("facilities", facilities)
        query.add("keyword", keyword)
        query.add("headcount", headcount)
        query.add("negotiableOnly", negotiableOnly)
        query.add("sort", sort)
        query.add("page", page)
        query.add("size", size)
        query.add("startDate", startDate)
        query.add("endDate", endDate)
        query.add("purpose", purpose)
        return Endpoint(.get, "spaces", query: query, access: .anonymous)
    }

    static func space(id: Int64) -> Endpoint<SpaceDetailDTO> {
        return Endpoint(.get, "spaces/\(id)", access: .optional)
    }

    static func spaceReviews(id: Int64, page: Int = 0, size: Int = 100) -> Endpoint<Page<ReviewDTO>> {
        var query = APIQuery()
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "spaces/\(id)/reviews", query: query, access: .anonymous)
    }

    static func favorite(id: Int64) -> Endpoint<FavoriteDTO> {
        return Endpoint(.put, "spaces/\(id)/favorite")
    }

    static func unfavorite(id: Int64) -> Endpoint<FavoriteDTO> {
        return Endpoint(.delete, "spaces/\(id)/favorite")
    }

    static func openConversation(spaceId: Int64) -> Endpoint<ConversationDTO> {
        return Endpoint(.post, "spaces/\(spaceId)/conversations")
    }

    static func markers(
        swLat: Double,
        swLng: Double,
        neLat: Double,
        neLng: Double,
        activityType: String? = nil,
        maxPrice: Int? = nil
    ) -> Endpoint<SpaceMapResponse> {
        var query = APIQuery()
        query.add("swLat", swLat)
        query.add("swLng", swLng)
        query.add("neLat", neLat)
        query.add("neLng", neLng)
        query.add("activityType", activityType)
        query.add("maxPrice", maxPrice)
        return Endpoint(.get, "spaces/map", query: query, access: .anonymous)
    }

    static func recommendations(
        purpose: String? = nil,
        activityType: String? = nil,
        startDate: String? = nil,
        endDate: String? = nil,
        limit: Int? = nil
    ) -> Endpoint<[RecommendationResponse]> {
        var query = APIQuery()
        query.add("purpose", purpose)
        query.add("activityType", activityType)
        query.add("startDate", startDate)
        query.add("endDate", endDate)
        query.add("limit", limit)
        return Endpoint(.get, "spaces/recommendations", query: query, access: .anonymous)
    }
}
