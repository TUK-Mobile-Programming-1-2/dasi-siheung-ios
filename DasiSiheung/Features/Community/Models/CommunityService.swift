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

struct CommunityPostCreationUnconfirmed: Error {}

struct CommunityPostPartialSave: Error {
    let draft: CommunityPostDraft
    var needsPhotoReview = false
}

enum CommunityPaging {
    static let feedPageSize = 20
    static let commentPageSize = 100
}

/// 여러 구독자(피드·상세)에게 변경 revision을 브로드캐스트한다.
final class CommunityRevisionBroadcaster: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    private var continuations: [UUID: AsyncStream<Int>.Continuation] = [:]

    func stream() -> AsyncStream<Int> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<Int>.makeStream()
        lock.withLock {
            continuations[id] = continuation
        }
        continuation.onTermination = { [weak self] _ in
            self?.remove(id)
        }
        return stream
    }

    func bump() {
        let targets: (Int, [AsyncStream<Int>.Continuation]) = lock.withLock {
            value += 1
            return (value, Array(continuations.values))
        }
        for continuation in targets.1 {
            continuation.yield(targets.0)
        }
    }

    private func remove(_ id: UUID) {
        _ = lock.withLock {
            continuations.removeValue(forKey: id)
        }
    }
}

/// 운영 백엔드와 연결되는 동네생활 서비스 구현.
final class LiveCommunityService: CommunityServiceProtocol, @unchecked Sendable {
    let neighborhood: String = "시흥"

    private let client: APIClient
    private let blockStore: ServerBlockListStore
    private let broadcaster = CommunityRevisionBroadcaster()

    var revision: AsyncStream<Int> {
        broadcaster.stream()
    }

    init(client: APIClient = .shared, blockStore: ServerBlockListStore = .shared) {
        self.client = client
        self.blockStore = blockStore
    }

    func feed(filter: CommunityFeedFilter, page: Int, pageSize: Int) async throws -> CommunityPostPage {
        let trimmedKeyword = String(filter.keyword.trimmingCharacters(in: .whitespacesAndNewlines).prefix(50))
        let pageDTO = try await client.send(
            Endpoints.posts(
                category: filter.category?.rawValue,
                keyword: trimmedKeyword.isEmpty ? nil : trimmedKeyword,
                page: page,
                size: pageSize
            )
        )
        let blocked = await blockStore.refreshIds()
        let myId = await client.snapshot.identity?.memberID

        let items = pageDTO.content
            .filter { dto in
                guard let authorId = dto.author?.id else { return true }
                return !blocked.contains(authorId)
            }
            .map { mapSummary($0, myId: myId) }

        return CommunityPostPage(items: items, hasMore: pageDTO.hasNext)
    }

    func post(id: String) async throws -> CommunityPostDetail? {
        guard let post = try await postContent(id: id) else { return nil }
        let firstComments = try await comments(
            postId: id,
            postAuthorId: post.authorId,
            page: 0,
            pageSize: CommunityPaging.commentPageSize
        )
        return CommunityPostDetail(
            post: post,
            comments: firstComments.items,
            hasMoreComments: firstComments.hasMore
        )
    }

    func postContent(id: String) async throws -> CommunityPost? {
        guard let postId = Int64(id) else { return nil }
        do {
            let dto = try await client.send(Endpoints.post(id: postId))
            let myId = await client.snapshot.identity?.memberID
            return mapDetail(dto, myId: myId)
        } catch let error as APIError where error.status == 404 {
            return nil
        }
    }

    func comments(postId: String, postAuthorId: Int64?, page: Int, pageSize: Int) async throws -> CommunityCommentPage {
        guard let numericId = Int64(postId) else {
            return CommunityCommentPage(items: [], hasMore: false)
        }
        let pageDTO = try await client.send(Endpoints.comments(id: numericId, page: page, size: pageSize))
        let blocked = await blockStore.refreshIds()
        let myId = await client.snapshot.identity?.memberID

        let items = pageDTO.content
            .filter { dto in
                guard let authorId = dto.author?.id else { return true }
                return !blocked.contains(authorId)
            }
            .map { mapComment($0, postAuthorId: postAuthorId, myId: myId) }

        return CommunityCommentPage(items: items, hasMore: pageDTO.hasNext)
    }

    func addComment(postId: String, text: String) async throws -> CommunityComment {
        guard let numericId = Int64(postId) else {
            throw APIError(kind: .invalidResponse)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let dto = try await client.send(Endpoints.writeComment(id: numericId, body: CommentRequest(content: trimmed)))
        broadcaster.bump()
        let postDetail = try? await client.send(Endpoints.post(id: numericId))
        let myId = await client.snapshot.identity?.memberID
        var mapped = mapComment(dto, postAuthorId: postDetail?.author?.id, myId: myId)
        if myId == nil {
            mapped.mine = true
        }
        return mapped
    }

    func editComment(commentId: String, text: String) async throws -> CommunityComment {
        guard let numericId = Int64(commentId) else {
            throw APIError(kind: .invalidResponse)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let dto = try await client.send(Endpoints.editComment(commentId: numericId, body: CommentRequest(content: trimmed)))
        let myId = await client.snapshot.identity?.memberID
        var mapped = mapComment(dto, postAuthorId: nil, myId: myId)
        mapped.edited = true
        return mapped
    }

    func submit(draft: CommunityPostDraft) async throws -> CommunityPost {
        guard let category = draft.category, category != .NOTICE else {
            throw APIError(kind: .server, body: APIErrorBody(code: "INVALID_INPUT"))
        }
        let localPhotos = draft.photos.compactMap(\.localData)
        // 글을 저장하기 전에 사진 형식·용량을 먼저 검증해 본문만 저장되는 일을 줄인다.
        if !localPhotos.isEmpty {
            _ = try Multipart.photos(localPhotos, for: .post)
        }

        let request = PostRequest(
            category: category.rawValue,
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            content: draft.body.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        let owner = await client.snapshot
        var pending = draft
        var dto: PostDetailDTO
        if let editingId = draft.editingId {
            guard let id = Int64(editingId) else { throw APIError(kind: .invalidResponse) }
            let current: PostDetailDTO?
            if draft.savedBody == request || draft.photoIDsBeforeUpload != nil {
                current = try await client.send(Endpoints.post(id: id), expected: owner)
            } else {
                current = nil
            }
            if let beforeUpload = draft.photoIDsBeforeUpload, let current, !localPhotos.isEmpty,
               current.photos.contains(where: { !beforeUpload.contains($0.id) }) {
                throw CommunityPostPartialSave(draft: pending, needsPhotoReview: true)
            }
            if draft.savedBody == request, let current {
                dto = current
            } else {
                dto = try await client.send(Endpoints.editPost(id: id, body: request), expected: owner)
                broadcaster.bump()
            }
        } else {
            try Task.checkCancellation()
            do {
                dto = try await client.send(Endpoints.writePost(body: request), expected: owner)
                guard dto.id > 0 else { throw CommunityPostCreationUnconfirmed() }
            } catch {
                if let failure = error as? APIError, failure.isDefiniteWriteRejection,
                   await client.snapshot == owner {
                    throw failure
                }
                broadcaster.bump()
                throw CommunityPostCreationUnconfirmed()
            }
            broadcaster.bump()
        }
        pending.editingId = String(dto.id)
        pending.savedBody = request
        // A successful delete is removed from the retry. A fresh GET also resolves
        // any delete that committed before the response was lost.
        if draft.savedBody != nil {
            let present = Set(dto.photos.map(\.id))
            pending.removedPhotoIds.removeAll { !present.contains($0) }
        }

        do {
            for photoId in pending.removedPhotoIds {
                _ = try await client.send(Endpoints.deletePostPhoto(id: dto.id, photoId: photoId), expected: owner)
                pending.removedPhotoIds.removeAll { $0 == photoId }
                dto.photos.removeAll { $0.id == photoId }
                broadcaster.bump()
            }
            if !localPhotos.isEmpty {
                pending.photoIDsBeforeUpload = Set(dto.photos.map(\.id))
                let uploaded = try await client.send(Endpoints.addPostPhotos(id: dto.id, photos: localPhotos), expected: owner)
                dto.photos.append(contentsOf: uploaded)
                broadcaster.bump()
            }
        } catch {
            throw CommunityPostPartialSave(draft: pending)
        }

        return mapDetail(dto, myId: owner.identity?.memberID)
    }

    func delete(postId: String) async throws {
        guard let numericId = Int64(postId) else {
            throw APIError(kind: .invalidResponse)
        }
        _ = try await client.send(Endpoints.deletePost(id: numericId))
        broadcaster.bump()
    }

    private func mapSummary(_ dto: PostSummaryDTO, myId: Int64?) -> CommunityPost {
        let thumbURL = CommonFormatters.resolveImageURL(dto.thumbnailUrl)
        let preview = (dto.contentPreview ?? "")
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
        return CommunityPost(
            id: String(dto.id),
            category: CommunityPostCategory(serverCode: dto.category),
            regionLabel: nil,
            title: dto.title,
            summary: preview,
            body: "",
            author: dto.author?.name ?? "",
            postedAgo: CommonFormatters.agoLabel(dto.createdAt),
            commentCount: dto.commentCount,
            tag: nil,
            photoCount: thumbURL == nil ? 0 : 1,
            photos: [],
            thumbnailURL: thumbURL,
            mine: myId != nil && dto.author?.id == myId,
            authorId: dto.author?.id
        )
    }

    private func mapDetail(_ dto: PostDetailDTO, myId: Int64?) -> CommunityPost {
        let mappedPhotos = dto.photos.compactMap { photoDTO -> CommunityPostPhoto? in
            guard let url = CommonFormatters.resolveImageURL(photoDTO.url) else { return nil }
            return CommunityPostPhoto(id: photoDTO.id, url: url)
        }
        let firstLine = dto.content
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""

        return CommunityPost(
            id: String(dto.id),
            category: CommunityPostCategory(serverCode: dto.category),
            regionLabel: nil,
            title: dto.title,
            summary: firstLine,
            body: dto.content,
            author: dto.author?.name ?? "",
            postedAgo: CommonFormatters.agoLabel(dto.createdAt),
            commentCount: dto.commentCount,
            tag: nil,
            photoCount: mappedPhotos.count,
            photos: mappedPhotos,
            thumbnailURL: mappedPhotos.first?.url,
            mine: dto.mine || (myId != nil && dto.author?.id == myId),
            authorId: dto.author?.id
        )
    }

    private func mapComment(_ dto: CommentDTO, postAuthorId: Int64?, myId: Int64?) -> CommunityComment {
        CommunityComment(
            id: String(dto.id),
            author: dto.author?.name ?? "",
            text: dto.content,
            byPostAuthor: postAuthorId != nil && dto.author?.id == postAuthorId,
            mine: myId != nil && dto.author?.id == myId,
            authorId: dto.author?.id,
            edited: dto.editedAt != nil
        )
    }
}
