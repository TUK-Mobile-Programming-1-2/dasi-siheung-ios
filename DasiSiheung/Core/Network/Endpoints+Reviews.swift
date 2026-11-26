import Foundation

extension Endpoints {
    static func editReview(id: Int64, body: ReviewRequest) -> Endpoint<ReviewDTO> {
        return Endpoint(.put, "reviews/\(id)", body: .json(body))
    }

    static func deleteReview(id: Int64) -> Endpoint<EmptyResponse> {
        return Endpoint(.delete, "reviews/\(id)")
    }

    static func replyToReview(reviewId: Int64, body: ReviewReplyRequest) -> Endpoint<ReviewDTO> {
        return Endpoint(.post, "reviews/\(reviewId)/reply", body: .json(body))
    }
}
