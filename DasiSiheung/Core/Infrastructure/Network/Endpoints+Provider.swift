import Foundation

extension Endpoints {
    static func providerSpaces(
        status: String? = nil,
        page: Int = 0,
        size: Int = 20
    ) -> Endpoint<Page<ProviderSpaceSummaryResponse>> {
        var query = APIQuery()
        query.add("status", status)
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "provider/spaces", query: query)
    }

    static func providerSpace(spaceId: Int64) -> Endpoint<ProviderSpaceResponse> {
        return Endpoint(.get, "provider/spaces/\(spaceId)")
    }

    static func proofs(spaceId: Int64) -> Endpoint<[SpaceProofResponse]> {
        return Endpoint(.get, "provider/spaces/\(spaceId)/proofs")
    }

    static func providerApplications(
        status: String? = nil,
        spaceId: Int64? = nil,
        page: Int = 0,
        size: Int = 20
    ) -> Endpoint<Page<ApplicationSummaryDTO>> {
        var query = APIQuery()
        query.add("status", status)
        query.add("spaceId", spaceId)
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "provider/applications", query: query)
    }

    static func approveApplication(id: Int64) -> Endpoint<ApplicationDTO> {
        return Endpoint(.post, "provider/applications/\(id)/approve")
    }

    static func rejectApplication(id: Int64, body: RejectApplicationRequest) -> Endpoint<ApplicationDTO> {
        return Endpoint(.post, "provider/applications/\(id)/reject", body: .json(body))
    }

    static func providerReviews(
        replied: Bool? = nil,
        spaceId: Int64? = nil,
        page: Int = 0,
        size: Int = 20
    ) -> Endpoint<Page<ReviewDTO>> {
        var query = APIQuery()
        query.add("replied", replied)
        query.add("spaceId", spaceId)
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "provider/reviews", query: query)
    }

    static func registerSpace(body: SpaceWriteRequest) -> Endpoint<ProviderSpaceResponse> {
        return Endpoint(.post, "provider/spaces", body: .json(body))
    }

    static func updateSpace(spaceId: Int64, body: SpaceWriteRequest) -> Endpoint<ProviderSpaceResponse> {
        return Endpoint(.put, "provider/spaces/\(spaceId)", body: .json(body))
    }

    static func changeAvailableDates(
        spaceId: Int64,
        body: AvailableDatesRequest
    ) -> Endpoint<ProviderSpaceResponse> {
        return Endpoint(.put, "provider/spaces/\(spaceId)/available-dates", body: .json(body))
    }

    static func pause(spaceId: Int64) -> Endpoint<ProviderSpaceResponse> {
        return Endpoint(.post, "provider/spaces/\(spaceId)/pause")
    }

    static func resume(spaceId: Int64) -> Endpoint<ProviderSpaceResponse> {
        return Endpoint(.post, "provider/spaces/\(spaceId)/resume")
    }

    static func resubmit(spaceId: Int64) -> Endpoint<ProviderSpaceResponse> {
        return Endpoint(.post, "provider/spaces/\(spaceId)/resubmit")
    }

    static func reorderPhotos(spaceId: Int64, body: PhotoOrderRequest) -> Endpoint<[SpacePhotoDTO]> {
        return Endpoint(.put, "provider/spaces/\(spaceId)/photos/order", body: .json(body))
    }

    static func deleteSpacePhoto(spaceId: Int64, photoId: Int64) -> Endpoint<EmptyResponse> {
        return Endpoint(.delete, "provider/spaces/\(spaceId)/photos/\(photoId)")
    }

    static func deleteProof(spaceId: Int64, proofId: Int64) -> Endpoint<EmptyResponse> {
        return Endpoint(.delete, "provider/spaces/\(spaceId)/proofs/\(proofId)")
    }

    static func addSpacePhotos(spaceId: Int64, photos: [Data]) throws -> Endpoint<[SpacePhotoDTO]> {
        let upload = try Multipart.photos(photos, for: .space)
        return Endpoint(.post, "provider/spaces/\(spaceId)/photos", body: .multipart(upload))
    }

    static func addProof(spaceId: Int64, proofType: String, file: Data) throws -> Endpoint<SpaceProofResponse> {
        let upload = try Multipart.proof(file)
        var query = APIQuery()
        query.add("proofType", proofType)
        return Endpoint(.post, "provider/spaces/\(spaceId)/proofs", query: query, body: .multipart(upload))
    }
}
