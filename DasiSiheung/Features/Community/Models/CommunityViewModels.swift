import Foundation
import Observation

/// `@MainActor` 비동기 직렬화 잠금(iOS 17 지원).
@MainActor
private final class CommunityAsyncMutex {
    private var isLocked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func withLock<T>(_ body: () async throws -> T) async rethrows -> T {
        await lock()
        defer { unlock() }
        return try await body()
    }

    private func lock() async {
        if !isLocked {
            isLocked = true
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    private func unlock() {
        if waiters.isEmpty {
            isLocked = false
        } else {
            let next = waiters.removeFirst()
            next.resume()
        }
    }
}

// MARK: - COMM-01 동네생활 피드

@MainActor
@Observable
final class FeedViewModel {
    private(set) var filter = CommunityFeedFilter()
    private(set) var first: CommonLoadState<Void> = .pending
    private(set) var items: [CommunityPost] = []
    private(set) var hasMore = false
    private(set) var loadingMore = false
    private(set) var moreFailed = false
    let neighborhood: String

    @ObservationIgnored private let service: any CommunityServiceProtocol
    @ObservationIgnored private var page = 0
    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    @ObservationIgnored private var loadMoreTask: Task<Void, Never>?
    @ObservationIgnored private var revisionTask: Task<Void, Never>?

    init(service: any CommunityServiceProtocol = LiveCommunityService(), startImmediately: Bool = true) {
        self.service = service
        self.neighborhood = service.neighborhood
        if startImmediately {
            reload()
            observeRevisions()
        }
    }

    deinit {
        reloadTask?.cancel()
        loadMoreTask?.cancel()
        revisionTask?.cancel()
    }

    func selectCategory(_ category: CommunityPostCategory?) {
        guard filter.category != category else { return }
        filter.category = category
        reload()
    }

    func search(_ keyword: String) {
        let clamped = String(keyword.trimmingCharacters(in: .whitespacesAndNewlines).prefix(50))
        guard filter.keyword != clamped else { return }
        filter.keyword = clamped
        reload()
    }

    func reload() {
        reloadTask?.cancel()
        loadMoreTask?.cancel()
        loadMoreTask = nil
        page = 0
        let currentFilter = filter
        first = .pending
        loadingMore = false
        moreFailed = false

        reloadTask = Task { [weak self] in
            guard let self else { return }
            await self.performReload(filter: currentFilter)
        }
    }

    func loadMore() {
        guard case .loaded = first, hasMore, !loadingMore else { return }
        loadingMore = true
        moreFailed = false
        let currentFilter = filter
        let nextPage = page + 1

        loadMoreTask = Task { [weak self] in
            guard let self else { return }
            await self.performLoadMore(filter: currentFilter, nextPage: nextPage)
        }
    }

    /// 테스트에서 비동기 로드 완료를 기다릴 때 사용한다.
    func waitUntilIdle() async {
        while reloadTask != nil || loadMoreTask != nil {
            if let task = reloadTask {
                await task.value
            }
            if let task = loadMoreTask {
                await task.value
            }
        }
    }

    private func observeRevisions() {
        revisionTask = Task { [weak self, service] in
            for await _ in service.revision {
                if Task.isCancelled { return }
                self?.reload()
            }
        }
    }

    private func performReload(filter currentFilter: CommunityFeedFilter) async {
        defer { reloadTask = nil }
        let skeletonTask = CommonSkeletonTimer.schedule(delayMs: 300) { [weak self] in
            guard let self else { return }
            if case .pending = self.first {
                self.first = .skeleton
            }
        }
        defer { skeletonTask.cancel() }

        do {
            let result = try await service.feed(
                filter: currentFilter,
                page: 0,
                pageSize: CommunityPaging.feedPageSize
            )
            guard !Task.isCancelled else { return }
            first = .loaded(())
            items = result.items
            hasMore = result.hasMore
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            first = .failed
        }
    }

    private func performLoadMore(filter currentFilter: CommunityFeedFilter, nextPage: Int) async {
        defer { loadMoreTask = nil }
        do {
            let result = try await service.feed(
                filter: currentFilter,
                page: nextPage,
                pageSize: CommunityPaging.feedPageSize
            )
            guard !Task.isCancelled else { return }
            page = nextPage
            let existingIds = Set(items.map(\.id))
            let appended = result.items.filter { !existingIds.contains($0.id) }
            items.append(contentsOf: appended)
            hasMore = result.hasMore
            loadingMore = false
        } catch is CancellationError {
            loadingMore = false
            return
        } catch {
            guard !Task.isCancelled else { return }
            loadingMore = false
            moreFailed = true
        }
    }
}

// MARK: - COMM-02 게시글 상세

enum CommentPageLoadState: Equatable, Sendable {
    case idle
    case loading
    case failed
}

@MainActor
@Observable
final class PostDetailViewModel {
    let postId: String
    private(set) var state: CommonLoadState<CommunityPostDetail> = .pending
    private(set) var commentPageLoad: CommentPageLoadState = .idle
    private(set) var sending = false
    private(set) var deleting = false
    var errorMessage: String?

    @ObservationIgnored private let service: any CommunityServiceProtocol
    @ObservationIgnored private let detailMutex = CommunityAsyncMutex()
    @ObservationIgnored private var nextCommentPage = 1
    @ObservationIgnored private var submittedComments: [CommunityComment] = []
    @ObservationIgnored private var pendingTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var revisionTask: Task<Void, Never>?

    init(
        postId: String,
        service: any CommunityServiceProtocol = LiveCommunityService(),
        startImmediately: Bool = true
    ) {
        self.postId = postId
        self.service = service
        if startImmediately {
            reload()
            observeRevisions()
        }
    }

    deinit {
        pendingTasks.values.forEach { $0.cancel() }
        revisionTask?.cancel()
    }

    func reload() {
        trackTask { [weak self] in
            guard let self else { return }
            await self.performReload()
        }
    }

    func loadMoreComments() {
        guard let detail = state.dataOrNil,
              detail.hasMoreComments,
              commentPageLoad != .loading else { return }
        commentPageLoad = .loading
        trackTask { [weak self] in
            guard let self else { return }
            await self.performLoadMoreComments()
        }
    }

    func sendComment(_ text: String, onSent: @escaping () -> Void) {
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        guard case .loaded = state, !trimmed.isEmpty, !sending else { return }
        sending = true
        trackTask { [weak self] in
            guard let self else { return }
            await self.performSendComment(trimmed: trimmed, onSent: onSent)
        }
    }

    func editComment(commentId: String, text: String, onDone: @escaping () -> Void) {
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
        guard !trimmed.isEmpty, !sending else { return }
        sending = true
        trackTask { [weak self] in
            guard let self else { return }
            await self.performEditComment(commentId: commentId, trimmed: trimmed, onDone: onDone)
        }
    }

    func delete(onDeleted: @escaping () -> Void) {
        guard !deleting else { return }
        deleting = true
        trackTask { [weak self] in
            guard let self else { return }
            await self.performDelete(onDeleted: onDeleted)
        }
    }

    func consumeErrorMessage() {
        errorMessage = nil
    }

    /// 테스트에서 보류 중인 작업 완료를 기다릴 때 사용한다.
    func waitUntilIdle() async {
        while !pendingTasks.isEmpty {
            let batch = Array(pendingTasks.values)
            for task in batch {
                await task.value
            }
        }
    }

    private func trackTask(_ operation: @escaping @MainActor () async -> Void) {
        let id = UUID()
        let task = Task { @MainActor [weak self] in
            defer { self?.pendingTasks.removeValue(forKey: id) }
            await operation()
        }
        pendingTasks[id] = task
    }

    private func observeRevisions() {
        revisionTask = Task { [weak self, service] in
            for await _ in service.revision {
                if Task.isCancelled { return }
                guard let self else { return }
                await self.detailMutex.withLock {
                    if case .loaded = self.state {
                        try? await self.refreshDetail(pagesToLoad: self.nextCommentPage)
                    }
                }
            }
        }
    }

    private func performReload() async {
        await detailMutex.withLock {
            state = .pending
            if commentPageLoad == .failed {
                commentPageLoad = .idle
            }
            let skeletonTask = CommonSkeletonTimer.schedule(delayMs: 300) { [weak self] in
                guard let self else { return }
                if case .pending = self.state {
                    self.state = .skeleton
                }
            }
            defer { skeletonTask.cancel() }

            do {
                try await refreshDetail(pagesToLoad: 1)
            } catch is CancellationError {
                return
            } catch {
                state = .failed
            }
        }
    }

    private func refreshDetail(pagesToLoad: Int) async throws {
        guard let detail = try await service.post(id: postId) else {
            throw APIError(kind: .http, status: 404)
        }
        var comments = detail.comments
        var page = 1
        var hasMore = detail.hasMoreComments
        while page < pagesToLoad && hasMore {
            let result = try await service.comments(
                postId: postId,
                postAuthorId: detail.post.authorId,
                page: page,
                pageSize: CommunityPaging.commentPageSize
            )
            comments.append(contentsOf: result.items)
            hasMore = result.hasMore
            page += 1
        }
        if commentPageLoad == .failed && (!hasMore || page != nextCommentPage) {
            commentPageLoad = .idle
        }
        nextCommentPage = page
        state = .loaded(
            CommunityPostDetail(
                post: detail.post,
                comments: mergeComments(comments),
                hasMoreComments: hasMore
            )
        )
    }

    private func performLoadMoreComments() async {
        await detailMutex.withLock {
            defer {
                if commentPageLoad == .loading {
                    commentPageLoad = .idle
                }
            }
            do {
                guard let current = state.dataOrNil, current.hasMoreComments else { return }
                let overlapPage: CommunityCommentPage? = if nextCommentPage > 0 {
                    try await service.comments(
                        postId: postId,
                        postAuthorId: current.post.authorId,
                        page: nextCommentPage - 1,
                        pageSize: CommunityPaging.commentPageSize
                    )
                } else {
                    nil
                }
                let overlap = overlapPage?.items ?? []
                let hasNextPage = overlapPage == nil || (overlapPage?.hasMore ?? false)
                let result: CommunityCommentPage? = if hasNextPage {
                    try await service.comments(
                        postId: postId,
                        postAuthorId: current.post.authorId,
                        page: nextCommentPage,
                        pageSize: CommunityPaging.commentPageSize
                    )
                } else {
                    nil
                }

                let submittedIds = Set(submittedComments.map(\.id))
                let pagedComments = current.comments.filter { !submittedIds.contains($0.id) }
                if hasNextPage {
                    nextCommentPage += 1
                }
                let merged = mergeComments(pagedComments + overlap + (result?.items ?? []))
                state = .loaded(
                    CommunityPostDetail(
                        post: current.post,
                        comments: merged,
                        hasMoreComments: result?.hasMore ?? false
                    )
                )
            } catch is CancellationError {
                return
            } catch {
                commentPageLoad = .failed
            }
        }
    }

    private func mergeComments(_ pagedComments: [CommunityComment]) -> [CommunityComment] {
        var seen = Set<String>()
        var uniqueComments: [CommunityComment] = []
        for comment in pagedComments where seen.insert(comment.id).inserted {
            uniqueComments.append(comment)
        }
        let loadedIds = Set(uniqueComments.map(\.id))
        submittedComments.removeAll { loadedIds.contains($0.id) }
        return uniqueComments + submittedComments
    }

    private func performSendComment(trimmed: String, onSent: @escaping () -> Void) async {
        defer { sending = false }
        do {
            let sent = try await detailMutex.withLock { () async throws -> Bool in
                guard var detail = state.dataOrNil else { return false }
                let comment = try await service.addComment(postId: postId, text: trimmed)
                if !detail.comments.contains(where: { $0.id == comment.id }) {
                    submittedComments.append(comment)
                    detail.post.commentCount += 1
                    detail.comments.append(comment)
                    state = .loaded(detail)
                }
                return true
            }
            if sent {
                onSent()
            }
        } catch is CancellationError {
            return
        } catch let apiError as APIError {
            errorMessage = apiError.errorDescription ?? "댓글을 등록하지 못했어요. 잠시 뒤 다시 시도해 주세요."
        } catch {
            errorMessage = "댓글을 등록하지 못했어요. 잠시 뒤 다시 시도해 주세요."
        }
    }

    private func performEditComment(commentId: String, trimmed: String, onDone: @escaping () -> Void) async {
        defer { sending = false }
        do {
            try await detailMutex.withLock {
                let edited = try await service.editComment(commentId: commentId, text: trimmed)
                let transform: (CommunityComment) -> CommunityComment = { comment in
                    guard comment.id == commentId else { return comment }
                    var updated = comment
                    updated.text = edited.text
                    updated.edited = true
                    return updated
                }
                submittedComments = submittedComments.map(transform)
                if var detail = state.dataOrNil {
                    detail.comments = detail.comments.map(transform)
                    state = .loaded(detail)
                }
            }
            onDone()
        } catch is CancellationError {
            return
        } catch let apiError as APIError {
            errorMessage = apiError.errorDescription ?? "댓글을 수정하지 못했어요. 잠시 뒤 다시 시도해 주세요."
        } catch {
            errorMessage = "댓글을 수정하지 못했어요. 잠시 뒤 다시 시도해 주세요."
        }
    }

    private func performDelete(onDeleted: @escaping () -> Void) async {
        defer { deleting = false }
        do {
            try await service.delete(postId: postId)
            onDeleted()
        } catch is CancellationError {
            return
        } catch {
            errorMessage = "게시글을 삭제하지 못했어요. 잠시 뒤 다시 시도해 주세요."
        }
    }
}

// MARK: - COMM-03 글쓰기·수정

enum PostSubmitPhase: Equatable, Sendable {
    case editing
    case submitting
    case failed
    case creationUnconfirmed
}

@MainActor
@Observable
final class PostWriteViewModel {
    private(set) var draft: CommunityPostDraft
    private(set) var phase: PostSubmitPhase = .editing
    private(set) var isLoadingEditData: Bool = false
    private(set) var needsPhotoReview = false
    var savedPostID: String? { draft.savedBody == nil ? nil : draft.editingId }
    var editLoadFailed: Bool { isEdit && original == nil && !isLoadingEditData }
    var canSubmit: Bool {
        draft.isComplete && (!isEdit || original != nil) && !isLoadingEditData
            && (phase == .editing || phase == .failed) && !needsPhotoReview
    }

    @ObservationIgnored private let service: any CommunityServiceProtocol
    private var original: CommunityPostDraft?
    @ObservationIgnored private var editLoadTask: Task<Void, Never>?
    @ObservationIgnored private var submitTask: Task<Void, Never>?

    let isEdit: Bool

    init(
        startCategory: CommunityPostCategory? = nil,
        editingId: String? = nil,
        service: any CommunityServiceProtocol = LiveCommunityService()
    ) {
        self.service = service
        let cleanEditingId = editingId?.isEmpty == true ? nil : editingId
        self.isEdit = cleanEditingId != nil
        let initialCategory: CommunityPostCategory = if let startCategory, startCategory != .NOTICE {
            startCategory
        } else {
            .LOCAL_NEWS
        }
        self.draft = CommunityPostDraft(category: initialCategory, editingId: cleanEditingId)

        retryEditLoad()
    }

    deinit {
        editLoadTask?.cancel()
        submitTask?.cancel()
    }

    func retryEditLoad() {
        guard isEdit, original == nil, !isLoadingEditData, let id = draft.editingId else { return }
        isLoadingEditData = true
        editLoadTask = Task { [weak self] in
            await self?.loadExistingPost(id: id)
        }
    }

    func updateTitle(_ value: String) {
        draft.title = String(value.prefix(CommunityPostDraft.titleMax))
    }

    func updateBody(_ value: String) {
        draft.body = String(value.prefix(CommunityPostDraft.bodyMax))
    }

    func selectCategory(_ category: CommunityPostCategory) {
        guard category != .NOTICE else { return }
        draft.category = category
    }

    func addLocalPhotoData(_ data: Data) {
        guard draft.photos.count < CommunityPostDraft.photoMax else { return }
        draft.photos.append(.local(id: UUID(), data: data))
    }

    func removePhoto(id: String) {
        guard let index = draft.photos.firstIndex(where: { $0.id == id }) else { return }
        let removed = draft.photos.remove(at: index)
        if case .existing(let photoId, _) = removed, !draft.removedPhotoIds.contains(photoId) {
            draft.removedPhotoIds.append(photoId)
        }
    }

    var needsLeaveConfirm: Bool {
        if isEdit {
            return original != nil && draft != original
        }
        return !draft.isEmpty
    }

    func submit(onDone: @escaping (String) -> Void) {
        let previous = phase
        guard canSubmit else { return }
        phase = .submitting
        let snapshot = draft

        submitTask = Task { [weak self] in
            guard let self else { return }
            defer { self.submitTask = nil }
            do {
                let post = try await self.service.submit(draft: snapshot)
                guard !Task.isCancelled else {
                    if self.phase == .submitting { self.phase = previous }
                    return
                }
                self.phase = .editing
                onDone(post.id)
            } catch is CommunityPostCreationUnconfirmed {
                self.phase = .creationUnconfirmed
            } catch let partial as CommunityPostPartialSave {
                self.draft = partial.draft
                self.needsPhotoReview = partial.needsPhotoReview
                self.phase = .failed
            } catch is CancellationError {
                if self.phase == .submitting {
                    self.phase = previous
                }
            } catch {
                self.phase = .failed
            }
        }
    }

    func backToEditing() {
        guard phase == .failed else { return }
        phase = .editing
    }

    func waitUntilIdle() async {
        if let editLoadTask {
            await editLoadTask.value
        }
        if let submitTask {
            await submitTask.value
        }
    }

    private func loadExistingPost(id: String) async {
        defer {
            isLoadingEditData = false
            editLoadTask = nil
        }
        guard let post = try? await service.postContent(id: id), !Task.isCancelled else { return }
        let loaded = CommunityPostDraft(
            category: post.category == .NOTICE ? .LOCAL_NEWS : post.category,
            title: post.title,
            body: post.body,
            photos: post.photos.map { .existing(photoId: $0.id, url: $0.url) },
            removedPhotoIds: [],
            editingId: post.id
        )
        original = loaded
        draft = loaded
    }
}
