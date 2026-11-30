import Foundation

extension Endpoints {
    static func posts(
        category: String? = nil,
        keyword: String? = nil,
        page: Int = 0,
        size: Int = 20
    ) -> Endpoint<Page<PostSummaryDTO>> {
        var query = APIQuery()
        query.add("category", category)
        query.add("keyword", keyword)
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "community/posts", query: query, access: .anonymous)
    }

    static func post(id: Int64) -> Endpoint<PostDetailDTO> {
        return Endpoint(.get, "community/posts/\(id)", access: .optional)
    }

    static func writePost(body: PostRequest) -> Endpoint<PostDetailDTO> {
        return Endpoint(.post, "community/posts", body: .json(body))
    }

    static func editPost(id: Int64, body: PostRequest) -> Endpoint<PostDetailDTO> {
        return Endpoint(.put, "community/posts/\(id)", body: .json(body))
    }

    static func deletePost(id: Int64) -> Endpoint<EmptyResponse> {
        return Endpoint(.delete, "community/posts/\(id)")
    }

    static func comments(id: Int64, page: Int = 0, size: Int = 100) -> Endpoint<Page<CommentDTO>> {
        var query = APIQuery()
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "community/posts/\(id)/comments", query: query, access: .anonymous)
    }

    static func addPostPhotos(id: Int64, photos: [Data]) throws -> Endpoint<[PostPhotoDTO]> {
        let upload = try Multipart.photos(photos, for: .post)
        return Endpoint(.post, "community/posts/\(id)/photos", body: .multipart(upload))
    }

    static func deletePostPhoto(id: Int64, photoId: Int64) -> Endpoint<EmptyResponse> {
        return Endpoint(.delete, "community/posts/\(id)/photos/\(photoId)")
    }

    static func writeComment(id: Int64, body: CommentRequest) -> Endpoint<CommentDTO> {
        return Endpoint(.post, "community/posts/\(id)/comments", body: .json(body))
    }

    static func editComment(commentId: Int64, body: CommentRequest) -> Endpoint<CommentDTO> {
        return Endpoint(.patch, "community/comments/\(commentId)", body: .json(body))
    }

    static func deleteComment(commentId: Int64) -> Endpoint<EmptyResponse> {
        return Endpoint(.delete, "community/comments/\(commentId)")
    }
}
