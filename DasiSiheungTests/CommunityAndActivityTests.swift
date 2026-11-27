import UIKit
import XCTest
@testable import DasiSiheung

@MainActor
final class CommunityAndActivityTests: XCTestCase {
    private enum StubError: Error {
        case network
    }

    private struct StubBlockBackend: BlockListBackendProtocol {
        let blockedIDs: [Int64]

        func fetchBlocksPage(page: Int, size: Int) async throws -> Page<BlockedMemberDTO> {
            let items = blockedIDs.map { BlockedMemberDTO(id: $0, name: "차단\($0)", profileImageUrl: nil, blockedAt: nil) }
            return Page(content: items, page: 0, size: size, totalElements: Int64(items.count), totalPages: 1, hasNext: false)
        }

        func block(memberId: Int64) async throws {}
        func unblock(memberId: Int64) async throws {}
        func currentScopeKey() async -> Int64? { 1 }
    }

    private final class CommunityStubHTTP: URLProtocol {
        typealias Handler = @Sendable (URLRequest) -> (Int, String)
        private static let lock = NSLock()
        private static var handlers: [String: Handler] = [:]

        static func register(host: String, handler: Handler?) {
            lock.withLock { handlers[host] = handler }
        }

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            let url = request.url!
            let handler = Self.lock.withLock { Self.handlers[url.host ?? ""] }
            guard let handler else {
                client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
                return
            }
            let (status, json) = handler(request)
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(json.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }

        override func stopLoading() {}
    }

    // MARK: - Helpers & Dates

    nonisolated private static func seoulDate(year: Int, month: Int, day: Int) -> Date {
        CommonFormatters.seoulCalendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func seoulDate(year: Int, month: Int, day: Int) -> Date {
        Self.seoulDate(year: year, month: month, day: day)
    }

    private func makeApp(
        id: String,
        spaceId: String = "1",
        spaceName: String = "정왕역 인근 공방 갤러리",
        status: ActivityApplicationStatus,
        start: Date,
        end: Date,
        completedAt: Date? = nil
    ) -> ActivityApplication {
        ActivityApplication(
            id: id,
            spaceId: spaceId,
            spaceName: spaceName,
            activitySummary: "체험 클래스 · 원데이",
            startDate: start,
            endDate: end,
            days: 1,
            proposedPrice: 40_000,
            finalPrice: (status == .confirmed || status == .completed) ? 40_000 : nil,
            appliedAt: "2026.10.01",
            conflictAt: nil,
            completedAt: completedAt,
            status: status,
            negotiation: .none,
            respondingSide: nil,
            thumbnailURL: nil
        )
    }

    // MARK: - Mock Community Service

    private final class MockCommunityService: CommunityServiceProtocol, @unchecked Sendable {
        let neighborhood: String = "시흥"
        private let broadcaster = CommunityRevisionBroadcaster()
        var revision: AsyncStream<Int> { broadcaster.stream() }

        var posts: [CommunityPost] = []
        var commentsByPost: [String: [CommunityComment]] = [:]
        var nextFeedError: Error?
        var nextPostError: Error?
        var nextCommentsError: Error?
        var nextCommentsErrorForPage: [Int: Error] = [:]
        var nextEditCommentError: Error?
        var nextDeleteError: Error?
        var nextSubmitError: Error?

        var requestedFeedFilters: [(CommunityFeedFilter, Int, Int)] = []
        var requestedCommentPages: [Int] = []
        var submittedDrafts: [CommunityPostDraft] = []
        private var seq = 1

        var customFeedHandler: ((CommunityFeedFilter, Int, Int) async throws -> CommunityPostPage)?
        var customPostHandler: ((String) async throws -> CommunityPostDetail?)?
        var customCommentsHandler: ((String, Int64?, Int, Int) async throws -> CommunityCommentPage)?
        var customAddCommentHandler: ((String, String) async throws -> CommunityComment)?

        func feed(filter: CommunityFeedFilter, page: Int, pageSize: Int) async throws -> CommunityPostPage {
            requestedFeedFilters.append((filter, page, pageSize))
            if let error = nextFeedError {
                nextFeedError = nil
                throw error
            }
            if let customFeedHandler {
                return try await customFeedHandler(filter, page, pageSize)
            }
            let filtered = posts.filter { post in
                let matchesCat = filter.category == nil || post.category == filter.category
                let kw = filter.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
                let matchesKw = kw.isEmpty
                    || post.title.localizedCaseInsensitiveContains(kw)
                    || post.body.localizedCaseInsensitiveContains(kw)
                return matchesCat && matchesKw
            }
            let from = page * pageSize
            guard from < filtered.count else {
                return CommunityPostPage(items: [], hasMore: false)
            }
            let end = min(filtered.count, from + pageSize)
            return CommunityPostPage(items: Array(filtered[from..<end]), hasMore: end < filtered.count)
        }

        func post(id: String) async throws -> CommunityPostDetail? {
            if let error = nextPostError {
                nextPostError = nil
                throw error
            }
            if let customPostHandler {
                return try await customPostHandler(id)
            }
            guard let found = posts.first(where: { $0.id == id }) else { return nil }
            let all = commentsByPost[id] ?? []
            let first = Array(all.prefix(CommunityPaging.commentPageSize))
            return CommunityPostDetail(
                post: found,
                comments: first,
                hasMoreComments: all.count > CommunityPaging.commentPageSize
            )
        }

        func postContent(id: String) async throws -> CommunityPost? {
            try await post(id: id)?.post
        }

        func comments(postId: String, postAuthorId: Int64?, page: Int, pageSize: Int) async throws -> CommunityCommentPage {
            requestedCommentPages.append(page)
            if let pageError = nextCommentsErrorForPage.removeValue(forKey: page) {
                throw pageError
            }
            if let error = nextCommentsError {
                nextCommentsError = nil
                throw error
            }
            if let customCommentsHandler {
                return try await customCommentsHandler(postId, postAuthorId, page, pageSize)
            }
            let all = commentsByPost[postId] ?? []
            let from = min(page * pageSize, all.count)
            let to = min((page + 1) * pageSize, all.count)
            return CommunityCommentPage(items: Array(all[from..<to]), hasMore: to < all.count)
        }

        func addComment(postId: String, text: String) async throws -> CommunityComment {
            if let customAddCommentHandler {
                let comment = try await customAddCommentHandler(postId, text)
                broadcaster.bump()
                return comment
            }
            let comment = CommunityComment(
                id: "new-\(seq)",
                author: "홍길동",
                text: text,
                byPostAuthor: posts.first(where: { $0.id == postId })?.mine ?? false,
                mine: true,
                authorId: 100,
                edited: false
            )
            seq += 1
            commentsByPost[postId, default: []].append(comment)
            if let idx = posts.firstIndex(where: { $0.id == postId }) {
                posts[idx].commentCount += 1
            }
            broadcaster.bump()
            return comment
        }

        func editComment(commentId: String, text: String) async throws -> CommunityComment {
            if let error = nextEditCommentError {
                nextEditCommentError = nil
                throw error
            }
            return CommunityComment(
                id: commentId,
                author: "홍길동",
                text: text,
                byPostAuthor: false,
                mine: true,
                authorId: 100,
                edited: true
            )
        }

        func submit(draft: CommunityPostDraft) async throws -> CommunityPost {
            submittedDrafts.append(draft)
            if let error = nextSubmitError {
                nextSubmitError = nil
                throw error
            }
            let category = draft.category ?? .LOCAL_NEWS
            let id = draft.editingId ?? "created-\(seq)"
            seq += 1
            let photos: [CommunityPostPhoto] = draft.photos.enumerated().compactMap { idx, item in
                switch item {
                case .existing(let photoId, let url):
                    return CommunityPostPhoto(id: photoId, url: url)
                case .local:
                    return CommunityPostPhoto(
                        id: Int64(1000 + idx),
                        url: URL(string: "https://example.com/uploaded-\(idx).jpg")!
                    )
                }
            }
            let post = CommunityPost(
                id: id,
                category: category,
                title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
                summary: draft.body,
                body: draft.body.trimmingCharacters(in: .whitespacesAndNewlines),
                author: "홍길동",
                postedAgo: "방금",
                commentCount: 0,
                photoCount: photos.count,
                photos: photos,
                thumbnailURL: photos.first?.url,
                mine: true,
                authorId: 100
            )
            if let idx = posts.firstIndex(where: { $0.id == id }) {
                posts[idx] = post
            } else {
                posts.insert(post, at: 0)
            }
            broadcaster.bump()
            return post
        }

        func delete(postId: String) async throws {
            if let error = nextDeleteError {
                nextDeleteError = nil
                throw error
            }
            posts.removeAll { $0.id == postId }
            broadcaster.bump()
        }
    }

    // MARK: - Mock Activity Service

    private final class MockActivityService: ActivityServiceProtocol, @unchecked Sendable {
        var applications: [ActivityApplication] = []
        var favorites: [ActivityFavoriteSpace] = []
        var reviews: [ActivityMyReview] = []
        var recordedPhotos: [URL] = []
        var suggestion: ActivitySimilarSuggestion?

        var nextDeleteReviewError: Error?
        var nextSubmitReviewError: Error?
        var nextMyReviewsError: Error?
        var myReviewsCalls = 0
        var submittedReviews: [(ActivityApplication, ActivityReviewDraft)] = []

        func myApplications() async throws -> [ActivityApplication] {
            applications
        }

        func application(id: String) async throws -> ActivityApplication? {
            applications.first { $0.id == id }
        }

        func myFavorites() async throws -> [ActivityFavoriteSpace] {
            favorites
        }

        func unfavorite(spaceId: String) async throws {
            favorites.removeAll { $0.id == spaceId }
        }

        func similarSuggestion(for favorites: [ActivityFavoriteSpace]) async throws -> ActivitySimilarSuggestion? {
            suggestion
        }

        func myReviews() async throws -> [ActivityMyReview] {
            myReviewsCalls += 1
            if let error = nextMyReviewsError {
                nextMyReviewsError = nil
                throw error
            }
            return reviews
        }

        func review(id: String) async throws -> ActivityMyReview? {
            reviews.first { $0.id == id }
        }

        func submitReview(application: ActivityApplication, draft: ActivityReviewDraft) async throws -> ActivityMyReview {
            submittedReviews.append((application, draft))
            if let error = nextSubmitReviewError {
                nextSubmitReviewError = nil
                throw error
            }
            let updated = ActivityMyReview(
                id: draft.reviewId ?? "mr-new",
                applicationId: application.id,
                spaceId: application.spaceId,
                spaceName: application.spaceName,
                activity: "체험 클래스",
                usedAt: application.startDate,
                usedDays: application.days,
                rating: draft.rating,
                text: draft.text.trimmingCharacters(in: .whitespacesAndNewlines),
                photos: draft.photos.compactMap(\.remoteURL),
                writtenAt: CommunityAndActivityTests.seoulDate(year: 2026, month: 10, day: 15)
            )
            reviews.removeAll { $0.id == updated.id }
            reviews.insert(updated, at: 0)
            return updated
        }

        func deleteReview(reviewId: String) async throws {
            if let error = nextDeleteReviewError {
                nextDeleteReviewError = nil
                throw error
            }
            reviews.removeAll { $0.id == reviewId }
        }

        func recordedPhotoURLs(applicationId: String) async throws -> [URL] {
            recordedPhotos
        }
    }

    // MARK: - 1. 후기 기한 & 제출 조건

    func testReviewDeadlineBoundariesAndFormatting() {
        let completedDay = seoulDate(year: 2026, month: 10, day: 11)

        // 완료 다음 날 -> 13일 남음
        let day1 = ReviewRules.reviewDaysLeft(
            status: .completed,
            completedAt: completedDay,
            endDate: completedDay,
            today: seoulDate(year: 2026, month: 10, day: 12)
        )
        XCTAssertEqual(day1, 13)
        XCTAssertEqual(ReviewRules.formatDaysLeft(13), "13일 남음")

        // 14일차(마감 당일) -> 0 -> "오늘까지"
        let day14 = ReviewRules.reviewDaysLeft(
            status: .completed,
            completedAt: completedDay,
            endDate: completedDay,
            today: seoulDate(year: 2026, month: 10, day: 25)
        )
        XCTAssertEqual(day14, 0)
        XCTAssertEqual(ReviewRules.formatDaysLeft(0), "오늘까지")

        // 15일차(기한 초과) -> -1 (만료)
        let day15 = ReviewRules.reviewDaysLeft(
            status: .completed,
            completedAt: completedDay,
            endDate: completedDay,
            today: seoulDate(year: 2026, month: 10, day: 26)
        )
        XCTAssertEqual(day15, -1)

        // 이용 완료가 아닌 CONFIRMED -> nil
        let confirmed = ReviewRules.reviewDaysLeft(
            status: .confirmed,
            completedAt: nil,
            endDate: completedDay,
            today: seoulDate(year: 2026, month: 10, day: 12)
        )
        XCTAssertNil(confirmed)
    }

    func testActivityStateWritableFiltersCompletedWithin14DaysAndUnreviewed() {
        let today = seoulDate(year: 2026, month: 10, day: 25)
        let withinWindow = makeApp(
            id: "a-writable",
            status: .completed,
            start: seoulDate(year: 2026, month: 10, day: 11),
            end: seoulDate(year: 2026, month: 10, day: 11),
            completedAt: seoulDate(year: 2026, month: 10, day: 11) // 오늘까지(0일)
        )
        let alreadyReviewed = makeApp(
            id: "a-reviewed",
            status: .completed,
            start: seoulDate(year: 2026, month: 10, day: 15),
            end: seoulDate(year: 2026, month: 10, day: 15),
            completedAt: seoulDate(year: 2026, month: 10, day: 15)
        )
        let expired = makeApp(
            id: "a-expired",
            status: .completed,
            start: seoulDate(year: 2026, month: 10, day: 10),
            end: seoulDate(year: 2026, month: 10, day: 10),
            completedAt: seoulDate(year: 2026, month: 10, day: 10) // 15일차 (-1)
        )
        let confirmed = makeApp(
            id: "a-confirmed",
            status: .confirmed,
            start: seoulDate(year: 2026, month: 10, day: 26),
            end: seoulDate(year: 2026, month: 10, day: 26)
        )

        let existingReview = ActivityMyReview(
            id: "r1",
            applicationId: "a-reviewed",
            spaceId: "1",
            spaceName: "공간",
            activity: "팝업",
            usedAt: seoulDate(year: 2026, month: 10, day: 15),
            usedDays: 1,
            rating: 5,
            text: "매우 만족했습니다!",
            photos: [],
            writtenAt: seoulDate(year: 2026, month: 10, day: 16)
        )

        let state = ActivityState(
            applications: .loaded([withinWindow, alreadyReviewed, expired, confirmed]),
            reviews: [existingReview],
            today: today
        )

        XCTAssertEqual(state.writable.map(\.id), ["a-writable"])
    }

    func testReviewDraftCanSubmitRequiresRatingAnd10TrimmedChars() {
        XCTAssertFalse(ActivityReviewDraft(applicationId: "a1", rating: 0, text: "아주 좋았어요 다시 올게요").canSubmit)
        XCTAssertFalse(ActivityReviewDraft(applicationId: "a1", rating: 5, text: "   좋아요   ").canSubmit)
        XCTAssertFalse(ActivityReviewDraft(applicationId: "a1", rating: 5, text: "123456789   ").canSubmit)
        XCTAssertTrue(ActivityReviewDraft(applicationId: "a1", rating: 1, text: " 1234567890 ").canSubmit)
        XCTAssertTrue(ActivityReviewDraft(applicationId: "a1", rating: 5, text: "조명이 좋아서 편했어요").canSubmit)
    }

    // MARK: - 2. 후기 수정 버그 수정 & 삭제 오류 토스트 검증

    func testWriteReviewEditPrefillsFromMyReviewsWhenPreloadedIsNil() async {
        let service = MockActivityService()
        let appDate = seoulDate(year: 2026, month: 10, day: 10)
        service.applications = [
            makeApp(id: "a7", status: .completed, start: appDate, end: appDate, completedAt: appDate)
        ]
        let remotePhoto = URL(string: "https://cdn.example.com/reviews/photo1.jpg")!
        service.reviews = [
            ActivityMyReview(
                id: "mr1",
                applicationId: "a7",
                spaceId: "1",
                spaceName: "정왕역 인근 공방 갤러리",
                activity: "체험 클래스",
                usedAt: appDate,
                usedDays: 1,
                rating: 4,
                text: "기존 후기 내용이 여기에 그대로 채워져야 해요.",
                photos: [remotePhoto],
                writtenAt: seoulDate(year: 2026, month: 10, day: 12)
            )
        ]

        let vm = WriteReviewViewModel(
            applicationId: "a7",
            reviewId: "mr1",
            preloadedReview: nil,
            service: service
        )
        XCTAssertTrue(vm.isEdit)
        XCTAssertTrue(vm.isLoadingEditData)

        await vm.waitUntilIdle()

        XCTAssertFalse(vm.isLoadingEditData)
        XCTAssertEqual(service.myReviewsCalls, 1)
        XCTAssertEqual(vm.draft.rating, 4)
        XCTAssertEqual(vm.draft.text, "기존 후기 내용이 여기에 그대로 채워져야 해요.")
        XCTAssertEqual(vm.draft.photos, [.remote(remotePhoto)])
        XCTAssertTrue(vm.draft.canSubmit)

        vm.setRating(5)
        vm.submit()
        await vm.waitUntilIdle()

        XCTAssertEqual(vm.phase, .done)
        XCTAssertEqual(service.submittedReviews.count, 1)
        XCTAssertEqual(service.submittedReviews.first?.1.reviewId, "mr1")
        XCTAssertEqual(service.submittedReviews.first?.1.rating, 5)
    }

    func testWriteReviewEditLoadFailureBlocksSubmitAndRecoversOnRetry() async {
        let service = MockActivityService()
        let appDate = seoulDate(year: 2026, month: 10, day: 10)
        service.applications = [
            makeApp(id: "a7", status: .completed, start: appDate, end: appDate, completedAt: appDate)
        ]
        let remotePhoto = URL(string: "https://cdn.example.com/reviews/photo1.jpg")!
        service.reviews = [
            ActivityMyReview(
                id: "mr1",
                applicationId: "a7",
                spaceId: "1",
                spaceName: "정왕역 인근 공방 갤러리",
                activity: "체험 클래스",
                usedAt: appDate,
                usedDays: 1,
                rating: 4,
                text: "기존 후기 내용이 실패 후 재시도로 복구되어야 해요.",
                photos: [remotePhoto],
                writtenAt: seoulDate(year: 2026, month: 10, day: 12)
            )
        ]
        service.nextMyReviewsError = StubError.network

        let vm = WriteReviewViewModel(
            applicationId: "a7",
            reviewId: "mr1",
            preloadedReview: nil,
            service: service
        )
        await vm.waitUntilIdle()

        XCTAssertTrue(vm.isEdit)
        XCTAssertFalse(vm.isLoadingEditData)
        XCTAssertTrue(vm.existingReviewLoadFailed)
        XCTAssertFalse(vm.hasLoadedExistingReview)
        XCTAssertFalse(vm.canSubmit)

        vm.setRating(5)
        vm.setText("원본을 불러오기 전에는 제출되면 안 되는 내용입니다.")
        XCTAssertFalse(vm.canSubmit)
        vm.submit()
        await vm.waitUntilIdle()
        XCTAssertTrue(service.submittedReviews.isEmpty)
        XCTAssertEqual(vm.phase, .editing)

        vm.retryApplication()
        await vm.waitUntilIdle()

        XCTAssertFalse(vm.existingReviewLoadFailed)
        XCTAssertTrue(vm.hasLoadedExistingReview)
        XCTAssertEqual(service.myReviewsCalls, 2)
        XCTAssertEqual(vm.draft.rating, 4)
        XCTAssertEqual(vm.draft.text, "기존 후기 내용이 실패 후 재시도로 복구되어야 해요.")
        XCTAssertEqual(vm.draft.photos, [.remote(remotePhoto)])
        XCTAssertTrue(vm.canSubmit)

        vm.setRating(5)
        vm.submit()
        await vm.waitUntilIdle()

        XCTAssertEqual(vm.phase, .done)
        XCTAssertEqual(service.submittedReviews.count, 1)
        XCTAssertEqual(service.submittedReviews.first?.1.reviewId, "mr1")
        XCTAssertEqual(service.submittedReviews.first?.1.rating, 5)
    }

    func testImportRecordedPhotosUsesRealRemoteURLsWithoutBrokenPlaceholdersAndCapsAt5() async {
        let service = MockActivityService()
        let appDate = seoulDate(year: 2026, month: 10, day: 10)
        service.applications = [
            makeApp(id: "a6", status: .completed, start: appDate, end: appDate, completedAt: appDate)
        ]
        service.recordedPhotos = (1...6).map {
            URL(string: "https://cdn.example.com/activity/photo-\($0).jpg")!
        }

        let vm = WriteReviewViewModel(applicationId: "a6", service: service)
        await vm.waitUntilIdle()

        XCTAssertNil(vm.recordedPhotoCount)
        vm.importRecordedPhotos()
        await vm.waitUntilIdle()

        XCTAssertEqual(vm.recordedPhotoCount, 6)
        XCTAssertEqual(vm.draft.photos.count, 5)
        for item in vm.draft.photos {
            guard case .remote(let url) = item else {
                return XCTFail("Expected .remote URL item, got \(item)")
            }
            XCTAssertEqual(url.scheme, "https")
            XCTAssertNotEqual(url.scheme, "existing")
            XCTAssertNotEqual(url.scheme, "record")
        }

        // 중복 URL 재불러오기 시 5장 초과/중복되지 않는다.
        vm.importRecordedPhotos()
        await vm.waitUntilIdle()
        XCTAssertEqual(vm.draft.photos.count, 5)
    }

    func testActivityConfirmDeleteFailureShowsErrorToastAndKeepsReview() async {
        let service = MockActivityService()
        let review = ActivityMyReview(
            id: "mr1",
            applicationId: "a7",
            spaceId: "1",
            spaceName: "정왕역 인근 공방 갤러리",
            activity: "체험 클래스",
            usedAt: seoulDate(year: 2026, month: 10, day: 10),
            usedDays: 1,
            rating: 5,
            text: "삭제 실패 시 토스트가 떠야 하는 후기입니다.",
            photos: [],
            writtenAt: seoulDate(year: 2026, month: 10, day: 12)
        )
        service.reviews = [review]
        service.nextDeleteReviewError = StubError.network

        let vm = ActivityViewModel(service: service)
        await vm.waitUntilIdle()
        XCTAssertEqual(vm.reviews.count, 1)

        vm.requestDelete(review)
        XCTAssertEqual(vm.deleteTarget?.id, "mr1")

        vm.confirmDelete()
        await vm.waitUntilIdle()

        XCTAssertNil(vm.deleteTarget)
        XCTAssertEqual(vm.reviews.count, 1)
        XCTAssertEqual(vm.toast.message, "후기를 삭제하지 못했어요. 잠시 뒤 다시 시도해 주세요.")
        XCTAssertEqual(vm.toast.tone, .error)

        // 이후 성공 시 정상 삭제 + 성공 토스트
        vm.requestDelete(review)
        vm.confirmDelete()
        await vm.waitUntilIdle()
        XCTAssertTrue(vm.reviews.isEmpty)
        XCTAssertEqual(vm.toast.message, "후기를 삭제했어요")
        XCTAssertEqual(vm.toast.tone, .success)
    }

    // MARK: - 3. 동네생활 피드 필터 · 검색 50자 · 페이징

    func testFeedFilterSearch50CharsAndPagingRetry() async {
        let service = MockCommunityService()
        service.posts = (1...26).map { index in
            CommunityPost(
                id: "p\(index)",
                category: index % 2 == 0 ? .SPACE_STORY : .LOCAL_NEWS,
                title: "시흥 공간 소식 \(index)",
                summary: "요약 \(index)",
                body: "본문 \(index)",
                author: "작성자\(index)",
                postedAgo: "1시간 전",
                commentCount: 0
            )
        }

        let vm = FeedViewModel(service: service)
        await vm.waitUntilIdle()

        XCTAssertEqual(vm.items.count, 20)
        XCTAssertTrue(vm.hasMore)

        // 다음 페이지 실패 -> moreFailed == true, 기존 20개 유지
        service.nextFeedError = StubError.network
        vm.loadMore()
        await vm.waitUntilIdle()
        XCTAssertTrue(vm.moreFailed)
        XCTAssertFalse(vm.loadingMore)
        XCTAssertEqual(vm.items.count, 20)

        // 다시 시도 -> 26개 완료
        vm.loadMore()
        await vm.waitUntilIdle()
        XCTAssertFalse(vm.moreFailed)
        XCTAssertEqual(vm.items.count, 26)
        XCTAssertFalse(vm.hasMore)

        // 카테고리 필터
        vm.selectCategory(.SPACE_STORY)
        await vm.waitUntilIdle()
        XCTAssertTrue(vm.items.allSatisfy { $0.category == .SPACE_STORY })

        // 글이 없는 카테고리(.NOTICE) -> loaded + empty
        vm.selectCategory(.NOTICE)
        await vm.waitUntilIdle()
        XCTAssertFalse(vm.first.isFailed)
        XCTAssertFalse(vm.first.isPendingOrSkeleton)
        XCTAssertTrue(vm.items.isEmpty)

        // 검색어 공백 trim + 50자 절단
        vm.selectCategory(nil)
        await vm.waitUntilIdle()
        let longQuery = "   " + String(repeating: "가", count: 65) + "   "
        vm.search(longQuery)
        await vm.waitUntilIdle()
        XCTAssertEqual(vm.filter.keyword.count, 50)
        XCTAssertEqual(vm.filter.keyword, String(repeating: "가", count: 50))
    }

    func testLiveCommunityServiceFiltersBlockedAuthorsInFeedAndComments() async throws {
        let host = UUID().uuidString.lowercased() + ".test"
        let keychainService = UUID().uuidString
        let suite = UUID().uuidString
        defer {
            CommunityStubHTTP.register(host: host, handler: nil)
            try? KeychainStore(service: keychainService).clear()
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }

        CommunityStubHTTP.register(host: host) { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/community/posts") {
                return (200, """
                {"success":true,"data":{"content":[
                    {"id":1,"category":"LOCAL_NEWS","title":"정상 글","author":{"id":100,"name":"도예가","role":"USER"},"commentCount":0,"viewCount":1},
                    {"id":2,"category":"LOCAL_NEWS","title":"차단된 글","author":{"id":999,"name":"차단자","role":"USER"},"commentCount":0,"viewCount":1}
                ],"page":0,"size":20,"totalElements":2,"totalPages":1,"hasNext":false}}
                """)
            }
            if path.hasSuffix("/community/posts/1/comments") {
                return (200, """
                {"success":true,"data":{"content":[
                    {"id":10,"postId":1,"author":{"id":100,"name":"도예가","role":"USER"},"content":"정상 댓글"},
                    {"id":11,"postId":1,"author":{"id":999,"name":"차단자","role":"USER"},"content":"차단 댓글"}
                ],"page":0,"size":100,"totalElements":2,"totalPages":1,"hasNext":false}}
                """)
            }
            return (404, #"{"success":false,"error":{"code":"NOT_FOUND"}}"#)
        }

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [CommunityStubHTTP.self]
        let apiClient = APIClient(
            baseURL: URL(string: "https://\(host)")!,
            configuration: config,
            store: KeychainStore(service: keychainService),
            cleaner: AccountStateCleaner(defaults: UserDefaults(suiteName: suite)!)
        )
        let blockStore = ServerBlockListStore(backend: StubBlockBackend(blockedIDs: [999]))
        let liveService = LiveCommunityService(client: apiClient, blockStore: blockStore)

        let feedPage = try await liveService.feed(filter: CommunityFeedFilter(), page: 0, pageSize: 20)
        XCTAssertEqual(feedPage.items.map(\.id), ["1"])

        let commentPage = try await liveService.comments(postId: "1", postAuthorId: 100, page: 0, pageSize: 100)
        XCTAssertEqual(commentPage.items.map(\.id), ["10"])
    }

    // MARK: - 4. 댓글 페이지 병합 & 게시글 삭제 실패 토스트

    func testCommentPageMergeHandlesFrontDeletionWithoutMissingShiftedComments() async {
        let service = MockCommunityService()
        let post = CommunityPost(
            id: "p1",
            category: .LOCAL_NEWS,
            title: "도예 마켓",
            summary: "요약",
            body: "본문",
            author: "도예가",
            postedAgo: "2시간 전",
            commentCount: 150,
            mine: false,
            authorId: 1
        )
        service.posts = [post]
        var allComments = (1...150).map { i in
            CommunityComment(id: "c\(i)", author: "유저\(i)", text: "댓글 \(i)")
        }
        service.customPostHandler = { _ in
            CommunityPostDetail(
                post: post,
                comments: Array(allComments.prefix(100)),
                hasMoreComments: allComments.count > 100
            )
        }
        service.customCommentsHandler = { _, _, page, size in
            let from = min(page * size, allComments.count)
            let to = min((page + 1) * size, allComments.count)
            return CommunityCommentPage(items: Array(allComments[from..<to]), hasMore: to < allComments.count)
        }

        let vm = PostDetailViewModel(postId: "p1", service: service)
        await vm.waitUntilIdle()
        XCTAssertEqual(vm.state.dataOrNil?.comments.count, 100)

        // 첫 페이지를 받은 뒤 앞쪽 c10 삭제 -> c101이 0페이지 끝으로 당겨짐
        allComments.remove(at: 9)

        // 다음 페이지 불러오기 시 0페이지 재조회 + 1페이지 조회로 c101 누락 없음
        vm.loadMoreComments()
        await vm.waitUntilIdle()

        let loadedIDs = vm.state.dataOrNil?.comments.map(\.id) ?? []
        XCTAssertTrue(loadedIDs.contains("c101"))
        XCTAssertTrue(loadedIDs.contains("c10")) // 이미 받아 둔 목록에 유지
        XCTAssertEqual(loadedIDs, (1...150).map { "c\($0)" })
        XCTAssertEqual(service.requestedCommentPages, [0, 1])
    }

    func testCommentSubmissionDeduplicationAndEditFailureToast() async {
        let service = MockCommunityService()
        var post = CommunityPost(
            id: "p1",
            category: .LOCAL_NEWS,
            title: "도예 마켓",
            summary: "요약",
            body: "본문",
            author: "도예가",
            postedAgo: "2시간 전",
            commentCount: 101
        )
        service.posts = [post]
        var allComments = (1...101).map { i in
            CommunityComment(id: "c\(i)", author: "유저\(i)", text: "댓글 \(i)")
        }
        service.customPostHandler = { _ in
            CommunityPostDetail(
                post: post,
                comments: Array(allComments.prefix(100)),
                hasMoreComments: allComments.count > 100
            )
        }
        service.customCommentsHandler = { _, _, page, size in
            let from = min(page * size, allComments.count)
            let to = min((page + 1) * size, allComments.count)
            return CommunityCommentPage(items: Array(allComments[from..<to]), hasMore: to < allComments.count)
        }
        service.customAddCommentHandler = { _, text in
            let comment = CommunityComment(id: "new-1", author: "홍길동", text: text, mine: true)
            allComments.append(comment)
            post.commentCount += 1
            return comment
        }

        let vm = PostDetailViewModel(postId: "p1", service: service)
        await vm.waitUntilIdle()

        var sentCleared = false
        vm.sendComment("새 댓글") { sentCleared = true }
        vm.loadMoreComments()
        await vm.waitUntilIdle()

        XCTAssertTrue(sentCleared)
        let loaded = vm.state.dataOrNil
        let loadedIDs = loaded?.comments.map(\.id) ?? []
        XCTAssertEqual(Set(loadedIDs).count, loadedIDs.count)
        XCTAssertEqual(loaded?.comments.last?.id, "new-1")
        XCTAssertEqual(loaded?.comments.last?.text, "새 댓글")
        XCTAssertEqual(loaded?.post.commentCount, 102)
    }

    func testCommentEditSuccessAndFailureToastPreservesOriginalText() async {
        let service = MockCommunityService()
        service.posts = [
            CommunityPost(
                id: "p1",
                category: .LOCAL_NEWS,
                title: "도예 마켓",
                summary: "요약",
                body: "본문",
                author: "도예가",
                postedAgo: "2시간 전",
                commentCount: 1
            )
        ]
        service.commentsByPost["p1"] = [
            CommunityComment(id: "c1", author: "홍길동", text: "처음 적은 댓글", mine: true)
        ]

        let vm = PostDetailViewModel(postId: "p1", service: service)
        await vm.waitUntilIdle()

        // 댓글 수정 성공 -> "(수정됨)" 플래그 반영
        var editDone = false
        vm.editComment(commentId: "c1", text: "  고친 댓글 내용  ") { editDone = true }
        await vm.waitUntilIdle()
        XCTAssertTrue(editDone)
        let updated = vm.state.dataOrNil?.comments.first { $0.id == "c1" }
        XCTAssertEqual(updated?.text, "고친 댓글 내용")
        XCTAssertEqual(updated?.edited, true)

        // 댓글 수정 실패 -> errorMessage 노출 및 기존 댓글 유지
        service.nextEditCommentError = APIError(
            kind: .server,
            status: 403,
            body: APIErrorBody(code: "FORBIDDEN", message: "작성자만 댓글을 수정할 수 있어요.")
        )
        var failedDone = false
        vm.editComment(commentId: "c1", text: "권한 없는 수정") { failedDone = true }
        await vm.waitUntilIdle()
        XCTAssertFalse(failedDone)
        XCTAssertEqual(vm.errorMessage, "작성자만 댓글을 수정할 수 있어요.")
        XCTAssertEqual(vm.state.dataOrNil?.comments.first { $0.id == "c1" }?.text, "고친 댓글 내용")
    }

    func testCommentPaginationStopsEarlyWhenPreviousPageBecomesLastAndPreservesSubmitted() async {
        let service = MockCommunityService()
        let post = CommunityPost(
            id: "p1",
            category: .LOCAL_NEWS,
            title: "도예 마켓",
            summary: "요약",
            body: "본문",
            author: "도예가",
            postedAgo: "2시간 전",
            commentCount: 101
        )
        service.posts = [post]
        var allComments = (1...101).map { i in
            CommunityComment(id: "c\(i)", author: "유저\(i)", text: "댓글 \(i)")
        }
        service.customPostHandler = { _ in
            CommunityPostDetail(
                post: post,
                comments: Array(allComments.prefix(100)),
                hasMoreComments: allComments.count > 100
            )
        }
        service.customCommentsHandler = { _, _, page, size in
            let from = min(page * size, allComments.count)
            let to = min((page + 1) * size, allComments.count)
            return CommunityCommentPage(items: Array(allComments[from..<to]), hasMore: to < allComments.count)
        }

        let vm = PostDetailViewModel(postId: "p1", service: service)
        await vm.waitUntilIdle()

        // c1이 삭제되어 0페이지(c2..c101) 자체가 hasMore == false가 됨
        allComments.remove(at: 0)
        vm.loadMoreComments()
        await vm.waitUntilIdle()

        XCTAssertEqual(service.requestedCommentPages, [0]) // page 1 요청 안 함
        let detail = vm.state.dataOrNil
        XCTAssertEqual(detail?.hasMoreComments, false)
        XCTAssertTrue(detail?.comments.contains(where: { $0.id == "c101" }) ?? false)
    }

    func testPostDeleteFailureSetsErrorToastMessageAndDoesNotNavigate() async {
        let service = MockCommunityService()
        service.posts = [
            CommunityPost(
                id: "p1",
                category: .LOCAL_NEWS,
                title: "내 글",
                summary: "요약",
                body: "본문",
                author: "홍길동",
                postedAgo: "방금",
                commentCount: 0,
                mine: true
            )
        ]
        service.nextDeleteError = StubError.network

        let vm = PostDetailViewModel(postId: "p1", service: service)
        await vm.waitUntilIdle()

        var deletedCalled = false
        vm.delete { deletedCalled = true }
        await vm.waitUntilIdle()

        XCTAssertFalse(deletedCalled)
        XCTAssertFalse(vm.deleting)
        XCTAssertEqual(vm.errorMessage, "게시글을 삭제하지 못했어요. 잠시 뒤 다시 시도해 주세요.")

        // 에러 소비 후 성공 삭제 검증
        vm.consumeErrorMessage()
        XCTAssertNil(vm.errorMessage)
        vm.delete { deletedCalled = true }
        await vm.waitUntilIdle()
        XCTAssertTrue(deletedCalled)
    }

    // MARK: - 5. 글쓰기 필수 항목 & 사진 수정

    func testEditLoadFailureBlocksSavingAndRetryFetchesOnlyOriginalPost() async throws {
        actor Requests {
            var originalReads = 0
            func reply(to request: URLRequest) -> Reply {
                switch (request.httpMethod, request.url?.path) {
                case ("POST", "/api/v1/auth/login"):
                    return .token("creator")
                case ("GET", "/api/v1/community/posts/42"):
                    originalReads += 1
                    if originalReads == 1 { return Reply(status: 503, json: "") }
                    return Reply(json: #"{"success":true,"data":{"id":42,"category":"SPACE_STORY","title":"기존 제목","content":"기존 본문","photos":[{"id":6,"url":"https://example.com/photo.jpg"}]}}"#)
                default:
                    XCTFail("Unexpected request: \(request.httpMethod ?? "") \(request.url?.path ?? "")")
                    return Reply(status: 503, json: "")
                }
            }
        }
        let requests = Requests()
        let client = try await makeLoggedInClient { await requests.reply(to: $0) }
        let vm = PostWriteViewModel(editingId: "42", service: LiveCommunityService(client: client))
        await vm.waitUntilIdle()
        XCTAssertTrue(vm.editLoadFailed)
        vm.updateTitle("임시 제목")
        vm.updateBody("임시 내용")
        XCTAssertFalse(vm.canSubmit)
        vm.submit { _ in XCTFail("원본을 읽기 전에는 저장하면 안 돼요") }
        await vm.waitUntilIdle()

        vm.retryEditLoad()
        await vm.waitUntilIdle()
        XCTAssertFalse(vm.editLoadFailed)
        XCTAssertTrue(vm.canSubmit)
        XCTAssertEqual(vm.draft.title, "기존 제목")
        XCTAssertEqual(vm.draft.body, "기존 본문")
        XCTAssertEqual(vm.draft.photos.count, 1)
        let originalReads = await requests.originalReads
        XCTAssertEqual(originalReads, 2)
    }

    func testFavoritesKeepsSummaryWhenIndividualDetailFails() async throws {
        let client = try await makeLoggedInClient { request in
            switch request.url?.path {
            case "/api/v1/auth/login":
                return .token("creator")
            case "/api/v1/members/me/favorites":
                return Reply(json: #"{"success":true,"data":{"content":[{"id":1,"title":"요약 1"},{"id":2,"title":"요약 2","dailyPrice":20000},{"id":3,"title":"요약 3"}],"page":0,"size":100,"totalElements":3,"totalPages":1,"hasNext":false}}"#)
            case "/api/v1/spaces/1":
                return Reply(json: #"{"success":true,"data":{"id":1,"title":"상세 1","status":"PUBLISHED"}}"#)
            case "/api/v1/spaces/2":
                return Reply(status: 503, json: "")
            case "/api/v1/spaces/3":
                return Reply(status: 404, json: "")
            default:
                XCTFail("Unexpected request: \(request.url?.path ?? "")")
                return Reply(status: 404, json: "")
            }
        }

        let favorites = try await LiveActivityService(client: client).myFavorites()
        XCTAssertEqual(favorites.map(\.id), ["1", "2", "3"])
        XCTAssertEqual(favorites.map(\.name), ["상세 1", "요약 2", "요약 3"])
        XCTAssertEqual(favorites.map(\.paused), [false, false, true])
        XCTAssertEqual(favorites[1].pricePerDay, 20_000)
    }

    private func makeLoggedInClient(_ handler: @escaping StubHTTP.Handler) async throws -> APIClient {
        let host = UUID().uuidString.lowercased() + ".test"
        let store = KeychainStore(service: UUID().uuidString)
        let suite = UUID().uuidString
        addTeardownBlock {
            StubHTTP.register(host: host, handler: nil)
            try store.clear()
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        StubHTTP.register(host: host, handler: handler)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubHTTP.self]
        let client = APIClient(
            baseURL: URL(string: "https://\(host)")!, configuration: config, store: store,
            cleaner: AccountStateCleaner(defaults: UserDefaults(suiteName: suite)!))
        _ = try await client.login(email: "creator", password: "test")
        return client
    }

    func testPostCreateWithoutUsableIDCannotBeRetriedFromSameDraft() async throws {
        for reply in [Reply(status: 408, json: ""), Reply(status: 503, json: ""), .empty] {
            let create = expectation(description: "POST dispatched only once for response \(reply.status)")
            create.assertForOverFulfill = true
            let client = try await makeLoggedInClient { request in
                if request.url?.lastPathComponent == "login" { return .token("creator") }
                XCTAssertEqual(request.httpMethod, "POST")
                XCTAssertEqual(request.url?.path, "/api/v1/community/posts")
                create.fulfill()
                return reply
            }
            let vm = PostWriteViewModel(service: LiveCommunityService(client: client))
            vm.updateTitle("새 글")
            vm.updateBody("복사할 수 있는 본문")
            vm.submit { _ in XCTFail("등록된 글 ID가 없어요") }
            await vm.waitUntilIdle()
            await fulfillment(of: [create], timeout: 1)

            XCTAssertEqual(vm.phase, .creationUnconfirmed)
            XCTAssertEqual(vm.draft.body, "복사할 수 있는 본문")
            vm.backToEditing()
            vm.submit { _ in XCTFail("등록 결과가 불명확한 글을 다시 보내면 안 돼요") }
            await vm.waitUntilIdle()
            XCTAssertFalse(vm.canSubmit)
            XCTAssertEqual(vm.phase, .creationUnconfirmed)
        }
    }

    func testPostCreateCanRetryAfterDefiniteRejection() async throws {
        actor Creates {
            var count = 0
            func respond() -> Reply {
                count += 1
                return count == 1
                    ? Reply(status: 400, json: #"{"success":false,"error":{"code":"INVALID_INPUT"}}"#)
                    : Reply(json: #"{"success":true,"data":{"id":42,"category":"LOCAL_NEWS","title":"새 글","content":"본문"}}"#)
            }
        }
        let creates = Creates()
        let client = try await makeLoggedInClient { request in
            if request.url?.lastPathComponent == "login" { return .token("creator") }
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/api/v1/community/posts")
            return await creates.respond()
        }
        let vm = PostWriteViewModel(service: LiveCommunityService(client: client))
        vm.updateTitle("새 글")
        vm.updateBody("본문")
        vm.submit { _ in XCTFail("유효성 오류가 반환돼야 해요") }
        await vm.waitUntilIdle()
        XCTAssertEqual(vm.phase, .failed)
        XCTAssertTrue(vm.canSubmit)

        var postedID: String?
        vm.submit { postedID = $0 }
        await vm.waitUntilIdle()
        XCTAssertEqual(postedID, "42")
        let count = await creates.count
        XCTAssertEqual(count, 2)
    }

    func testPostPhotoRetryUsesSavedPostWithoutRecreatingBody() async throws {
        actor Writes {
            var requests: [String] = []
            var uploads = 0

            func respond(to request: URLRequest) -> Reply {
                let path = request.url!.path
                if path.hasSuffix("/login") { return .token("creator") }
                requests.append("\(request.httpMethod ?? "") \(path)")
                switch path {
                case "/api/v1/community/posts", "/api/v1/community/posts/42":
                    return Reply(json: #"{"success":true,"data":{"id":42,"category":"LOCAL_NEWS","title":"새 글","content":"본문","photos":[]}}"#)
                case "/api/v1/community/posts/42/photos":
                    uploads += 1
                    return uploads == 1
                        ? Reply(status: 503, json: #"{"success":false,"error":{"code":"UNAVAILABLE"}}"#)
                        : Reply(json: #"{"success":true,"data":[{"id":6,"url":"https://example.com/photo.jpg"}]}"#)
                default:
                    return Reply(status: 404, json: "")
                }
            }
        }
        let writes = Writes()
        let host = UUID().uuidString.lowercased() + ".test"
        let store = KeychainStore(service: UUID().uuidString)
        let suite = UUID().uuidString
        defer {
            StubHTTP.register(host: host, handler: nil)
            try? store.clear()
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        }
        StubHTTP.register(host: host) { await writes.respond(to: $0) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubHTTP.self]
        let client = APIClient(
            baseURL: URL(string: "https://\(host)")!, configuration: config, store: store,
            cleaner: AccountStateCleaner(defaults: UserDefaults(suiteName: suite)!))
        _ = try await client.login(email: "creator", password: "test")
        let vm = PostWriteViewModel(service: LiveCommunityService(client: client))
        vm.updateTitle("새 글")
        vm.updateBody("본문")
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        vm.addLocalPhotoData(try XCTUnwrap(image.pngData()))

        vm.submit { _ in XCTFail("첫 사진 업로드는 실패해야 해요") }
        await vm.waitUntilIdle()
        XCTAssertEqual(vm.phase, .failed)
        XCTAssertEqual(vm.savedPostID, "42")
        XCTAssertEqual(vm.draft.photos.count, 1)

        var completed: String?
        vm.submit { completed = $0 }
        await vm.waitUntilIdle()
        XCTAssertEqual(completed, "42")
        let requests = await writes.requests
        XCTAssertEqual(requests, [
            "POST /api/v1/community/posts",
            "POST /api/v1/community/posts/42/photos",
            "GET /api/v1/community/posts/42",
            "POST /api/v1/community/posts/42/photos",
        ])
    }

    func testPostPartialSaveNeedsPhotoReviewDisablesRetryAndPreservesSavedPostID() async {
        let service = MockCommunityService()
        let vm = PostWriteViewModel(service: service)
        vm.updateTitle("사진 확인 글")
        vm.updateBody("본문은 저장되고 사진은 재확인이 필요해요.")
        vm.addLocalPhotoData(Data([0xFF, 0xD8, 0xFF, 0xE0]))

        var partialDraft = vm.draft
        partialDraft.editingId = "42"
        partialDraft.savedBody = PostRequest(
            category: CommunityPostCategory.LOCAL_NEWS.rawValue,
            title: "사진 확인 글",
            content: "본문은 저장되고 사진은 재확인이 필요해요."
        )
        service.nextSubmitError = CommunityPostPartialSave(draft: partialDraft, needsPhotoReview: true)

        vm.submit { _ in XCTFail("부분 저장 시 완료 콜백이 호출되면 안 돼요") }
        await vm.waitUntilIdle()

        XCTAssertEqual(vm.phase, .failed)
        XCTAssertTrue(vm.needsPhotoReview)
        XCTAssertEqual(vm.savedPostID, "42")
        XCTAssertFalse(vm.canSubmit)
        XCTAssertEqual(service.submittedDrafts.count, 1)

        vm.submit { _ in XCTFail("needsPhotoReview 상태에서 다시 제출하면 안 돼요") }
        await vm.waitUntilIdle()
        XCTAssertEqual(service.submittedDrafts.count, 1)
    }

    func testPostWriteValidationLimitsAndEditPhotoRemovalTracking() async {
        XCTAssertFalse(CommunityPostCategory.writableCases.contains(.NOTICE))
        XCTAssertEqual(CommunityPostCategory.writableCases.count, 4)

        let service = MockCommunityService()
        let existingPhoto1 = CommunityPostPhoto(id: 11, url: URL(string: "https://cdn.example.com/11.jpg")!)
        let existingPhoto2 = CommunityPostPhoto(id: 22, url: URL(string: "https://cdn.example.com/22.jpg")!)
        service.posts = [
            CommunityPost(
                id: "p-edit",
                category: .SPACE_STORY,
                title: "기존 제목",
                summary: "기존 내용",
                body: "기존 내용입니다.",
                author: "홍길동",
                postedAgo: "1일 전",
                commentCount: 0,
                photoCount: 2,
                photos: [existingPhoto1, existingPhoto2],
                thumbnailURL: existingPhoto1.url,
                mine: true
            )
        ]

        // 새 글쓰기 검증 (제목 2~100자, 본문 필수 5000자 제한)
        let writeVM = PostWriteViewModel(startCategory: .NOTICE, service: service)
        XCTAssertEqual(writeVM.draft.category, .LOCAL_NEWS) // NOTICE는 writable 기본값으로 대체
        XCTAssertFalse(writeVM.draft.isComplete)
        XCTAssertFalse(writeVM.needsLeaveConfirm)

        writeVM.updateTitle("가") // 1자 -> 미완성
        writeVM.updateBody("내용 입력")
        XCTAssertFalse(writeVM.draft.isComplete)
        XCTAssertTrue(writeVM.needsLeaveConfirm)

        writeVM.updateTitle(String(repeating: "제목", count: 60)) // 120자 -> 100자 절단
        XCTAssertEqual(writeVM.draft.title.count, 100)
        writeVM.updateBody(String(repeating: "본", count: 5500)) // 5500자 -> 5000자 절단
        XCTAssertEqual(writeVM.draft.body.count, 5000)
        XCTAssertTrue(writeVM.draft.isComplete)

        // 수정 모드: 기존 사진 URL 보존 + 삭제 시 removedPhotoIds 기록
        let editVM = PostWriteViewModel(editingId: "p-edit", service: service)
        await editVM.waitUntilIdle()

        XCTAssertTrue(editVM.isEdit)
        XCTAssertFalse(editVM.needsLeaveConfirm)
        XCTAssertEqual(
            editVM.draft.photos,
            [
                .existing(photoId: 11, url: existingPhoto1.url),
                .existing(photoId: 22, url: existingPhoto2.url),
            ]
        )

        let firstPhotoItemID = editVM.draft.photos[0].id
        editVM.removePhoto(id: firstPhotoItemID)
        XCTAssertEqual(editVM.draft.removedPhotoIds, [11])
        XCTAssertEqual(editVM.draft.photos, [.existing(photoId: 22, url: existingPhoto2.url)])
        XCTAssertTrue(editVM.needsLeaveConfirm)

        let localBytes = Data([0xFF, 0xD8, 0xFF, 0xE0])
        editVM.addLocalPhotoData(localBytes)
        XCTAssertEqual(editVM.draft.photos.count, 2)

        var doneId: String?
        editVM.submit { doneId = $0 }
        await editVM.waitUntilIdle()

        XCTAssertEqual(doneId, "p-edit")
        XCTAssertEqual(service.submittedDrafts.last?.removedPhotoIds, [11])
    }
}
