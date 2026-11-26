import Foundation

extension Endpoints {
    static func createInquiry(body: InquiryRequest) -> Endpoint<InquiryResponse> {
        return Endpoint(.post, "inquiries", body: .json(body))
    }

    static func inquiry(id: Int64) -> Endpoint<InquiryResponse> {
        return Endpoint(.get, "inquiries/\(id)")
    }

    static func addInquiryPhotos(id: Int64, photos: [Data]) throws -> Endpoint<InquiryResponse> {
        let upload = try Multipart.photos(photos, for: .inquiry)
        return Endpoint(.post, "inquiries/\(id)/photos", body: .multipart(upload))
    }
}
