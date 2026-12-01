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
