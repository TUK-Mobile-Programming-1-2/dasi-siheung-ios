import Foundation

/// 동네생활 피드·상세·댓글·글쓰기·삭제 서비스 계약.
protocol CommunityServiceProtocol: Sendable {
    var neighborhood: String { get }
    var revision: AsyncStream<Int> { get }

    func feed(filter: CommunityFeedFilter, page: Int, pageSize: Int) async throws -> CommunityPostPage
    func post(id: String) async throws -> CommunityPostDetail?
    func postContent(id: String) async throws -> CommunityPost?
    func comments(postId: String, postAuthorId: Int64?, page: Int, pageSize: Int) async throws -> CommunityCommentPage
    func addComment(postId: String, text: String) async throws -> CommunityComment
    func editComment(commentId: String, text: String) async throws -> CommunityComment
    func submit(draft: CommunityPostDraft) async throws -> CommunityPost
    func delete(postId: String) async throws
}
