import Foundation

extension Endpoints {
    static func apply(body: ApplicationRequest) -> Endpoint<ApplicationDTO> {
        return Endpoint(.post, "applications", body: .json(body))
    }

    static func myApplications(
        status: String? = nil,
        page: Int = 0,
        size: Int = 100
    ) -> Endpoint<Page<ApplicationSummaryDTO>> {
        var query = APIQuery()
        query.add("status", status)
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "applications", query: query)
    }

    static func application(id: Int64) -> Endpoint<ApplicationDTO> {
        return Endpoint(.get, "applications/\(id)")
    }

    static func cancelApplication(id: Int64, body: CancelApplicationRequest) -> Endpoint<ApplicationDTO> {
        return Endpoint(.post, "applications/\(id)/cancel", body: .json(body))
    }

    static func offer(id: Int64, body: PriceOfferRequest) -> Endpoint<ApplicationDTO> {
        return Endpoint(.post, "applications/\(id)/offers", body: .json(body))
    }

    static func acceptOffer(id: Int64) -> Endpoint<ApplicationDTO> {
        return Endpoint(.post, "applications/\(id)/offers/accept")
    }

    static func rejectOffer(id: Int64, body: RejectOfferRequest) -> Endpoint<ApplicationDTO> {
        return Endpoint(.post, "applications/\(id)/offers/reject", body: .json(body))
    }

    static func openApplicationConversation(id: Int64) -> Endpoint<ConversationDTO> {
        return Endpoint(.post, "applications/\(id)/conversation")
    }

    static func activityPhotos(id: Int64) -> Endpoint<[ActivityPhotoDTO]> {
        return Endpoint(.get, "applications/\(id)/activity-photos")
    }

    static func writeReview(applicationId: Int64, body: ReviewRequest) -> Endpoint<ReviewDTO> {
        return Endpoint(.post, "applications/\(applicationId)/review", body: .json(body))
    }

    static func deleteActivityPhoto(id: Int64, photoId: Int64) -> Endpoint<EmptyResponse> {
        return Endpoint(.delete, "applications/\(id)/activity-photos/\(photoId)")
    }

    static func uploadActivityPhotos(
        id: Int64,
        phase: String,
        photos: [Data]
    ) throws -> Endpoint<[ActivityPhotoDTO]> {
        let upload = try Multipart.photos(photos, for: .activity)
        var query = APIQuery()
        query.add("phase", phase)
        return Endpoint(.post, "applications/\(id)/activity-photos", query: query, body: .multipart(upload))
    }
}
