import Foundation
import Observation

// MARK: - ACT-01 / 03 / 04 내 활동 ViewModel

@MainActor
@Observable
final class ActivityViewModel {
    var tab: ActivityTab = .applications
    var filter: ActivityApplicationFilter = .all
    private(set) var applications: CommonLoadState<[ActivityApplication]> = .pending
    private(set) var favorites: CommonLoadState<[ActivityFavoriteSpace]> = .pending
    private(set) var similar: ActivitySimilarSuggestion?
    private(set) var editingFavorites: Bool = false
    private(set) var selectedFavorites: Set<String> = []
    private(set) var reviews: [ActivityMyReview] = []
    private(set) var reviewsFailed: Bool = false
    var deleteTarget: ActivityMyReview?
    let toast = DsToastState()

    @ObservationIgnored private let service: any ActivityServiceProtocol
    @ObservationIgnored private let todayProvider: () -> Date
    @ObservationIgnored private var applicationsTask: Task<Void, Never>?
    @ObservationIgnored private var favoritesTask: Task<Void, Never>?
    @ObservationIgnored private var reviewsTask: Task<Void, Never>?
    @ObservationIgnored private var mutationTask: Task<Void, Never>?

    var state: ActivityState {
        ActivityState(
            tab: tab,
            filter: filter,
            applications: applications,
            favorites: favorites,
            similar: similar,
            editingFavorites: editingFavorites,
            selectedFavorites: selectedFavorites,
            reviews: reviews,
            reviewsFailed: reviewsFailed,
            deleteTarget: deleteTarget,
            today: todayProvider()
        )
    }

    init(
        service: any ActivityServiceProtocol = LiveActivityService(),
        today: @escaping () -> Date = { Date() },
        startImmediately: Bool = true
    ) {
        self.service = service
        self.todayProvider = today
        if startImmediately {
            loadAll()
        }
    }

    deinit {
        applicationsTask?.cancel()
        favoritesTask?.cancel()
        reviewsTask?.cancel()
        mutationTask?.cancel()
    }

    func selectTab(_ tab: ActivityTab) {
        self.tab = tab
    }

    func selectFilter(_ filter: ActivityApplicationFilter) {
        self.filter = filter
    }

    func loadAll() {
        loadApplications()
        loadFavorites()
        loadReviews()
    }

    func retryApplications() {
        guard applications.isFailed else { return }
        loadApplications()
    }

    func retryFavorites() {
        guard favorites.isFailed else { return }
        loadFavorites()
    }

    func retryReviews() {
        loadReviews()
    }

    /// 하위 화면에서 돌아왔을 때 이미 불러온 목록이 있으면 스켈레톤 없이 조용히 갱신한다.
    func refreshQuietly() {
        if applications.dataOrNil != nil {
            applicationsTask?.cancel()
            applicationsTask = Task { [weak self] in
                guard let self else { return }
                defer { self.applicationsTask = nil }
                if let list = try? await self.service.myApplications(), !Task.isCancelled {
                    self.applications = .loaded(list)
                }
            }
        }
        if favorites.dataOrNil != nil {
            favoritesTask?.cancel()
            favoritesTask = Task { [weak self] in
                guard let self else { return }
                defer { self.favoritesTask = nil }
                if let list = try? await self.service.myFavorites(), !Task.isCancelled {
                    self.favorites = .loaded(list)
                    let ids = Set(list.map(\.id))
                    self.selectedFavorites = self.selectedFavorites.intersection(ids)
                    self.similar = try? await self.service.similarSuggestion(for: list)
                }
            }
        }
        reviewsTask?.cancel()
        reviewsTask = Task { [weak self] in
            guard let self else { return }
            defer { self.reviewsTask = nil }
            do {
                let list = try await self.service.myReviews()
                guard !Task.isCancelled else { return }
                self.reviews = list
                self.reviewsFailed = false
            } catch is CancellationError {
                return
            } catch {
                // 이미 보던 후기가 없으면 실패 상태를 유지한다.
                if self.reviews.isEmpty {
                    self.reviewsFailed = true
                }
            }
        }
    }

    func unfavorite(spaceId: String) {
        mutationTask = Task { [weak self] in
            guard let self else { return }
            defer { self.mutationTask = nil }
            do {
                try await self.service.unfavorite(spaceId: spaceId)
                guard !Task.isCancelled else { return }
                if var list = self.favorites.dataOrNil {
                    list.removeAll { $0.id == spaceId }
                    self.favorites = .loaded(list)
                    self.selectedFavorites.remove(spaceId)
                    self.similar = try? await self.service.similarSuggestion(for: list)
                }
                self.toast.show("찜을 해제했어요")
            } catch is CancellationError {
                return
            } catch {
                self.toast.show("찜을 해제하지 못했어요. 잠시 뒤 다시 시도해 주세요.", tone: .error)
            }
        }
    }

    func toggleEditFavorites() {
        editingFavorites.toggle()
        selectedFavorites.removeAll()
    }

    func toggleFavoriteSelection(spaceId: String) {
        if selectedFavorites.contains(spaceId) {
            selectedFavorites.remove(spaceId)
        } else {
            selectedFavorites.insert(spaceId)
        }
    }

    func removeSelectedFavorites() {
        let targets = selectedFavorites
        guard !targets.isEmpty else {
            editingFavorites = false
            return
        }
        mutationTask = Task { [weak self] in
            guard let self else { return }
            defer { self.mutationTask = nil }
            var succeeded = Set<String>()
            var hadFailure = false

            for id in targets {
                do {
                    try await self.service.unfavorite(spaceId: id)
                    succeeded.insert(id)
                } catch is CancellationError {
                    return
                } catch {
                    hadFailure = true
                }
            }

            if var list = self.favorites.dataOrNil, !succeeded.isEmpty {
                list.removeAll { succeeded.contains($0.id) }
                self.favorites = .loaded(list)
                self.similar = try? await self.service.similarSuggestion(for: list)
            }
            self.editingFavorites = false
            self.selectedFavorites.removeAll()

            if hadFailure {
                self.toast.show("찜을 해제하지 못했어요. 잠시 뒤 다시 시도해 주세요.", tone: .error)
            } else if !succeeded.isEmpty {
                self.toast.show("찜을 해제했어요")
            }
        }
    }

    func requestDelete(_ review: ActivityMyReview?) {
        deleteTarget = review
    }

    func confirmDelete() {
        guard let target = deleteTarget else { return }
        deleteTarget = nil
        mutationTask = Task { [weak self] in
            guard let self else { return }
            defer { self.mutationTask = nil }
            do {
                try await self.service.deleteReview(reviewId: target.id)
                guard !Task.isCancelled else { return }
                self.reviews.removeAll { $0.id == target.id }
                self.toast.show("후기를 삭제했어요")
            } catch is CancellationError {
                return
            } catch {
                self.toast.show("후기를 삭제하지 못했어요. 잠시 뒤 다시 시도해 주세요.", tone: .error)
            }
        }
    }

    func waitUntilIdle() async {
        while applicationsTask != nil || favoritesTask != nil || reviewsTask != nil || mutationTask != nil {
            if let task = applicationsTask { await task.value }
            if let task = favoritesTask { await task.value }
            if let task = reviewsTask { await task.value }
            if let task = mutationTask { await task.value }
        }
    }

    private func loadApplications() {
        applicationsTask?.cancel()
        applications = .pending
        applicationsTask = Task { [weak self] in
            guard let self else { return }
            defer { self.applicationsTask = nil }
            let skeletonTask = CommonSkeletonTimer.schedule(delayMs: 300) { [weak self] in
                guard let self else { return }
                if case .pending = self.applications {
                    self.applications = .skeleton
                }
            }
            defer { skeletonTask.cancel() }

            do {
                let list = try await self.service.myApplications()
                guard !Task.isCancelled else { return }
                self.applications = .loaded(list)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self.applications = .failed
            }
        }
    }

    private func loadFavorites() {
        favoritesTask?.cancel()
        favorites = .pending
        favoritesTask = Task { [weak self] in
            guard let self else { return }
            defer { self.favoritesTask = nil }
            let skeletonTask = CommonSkeletonTimer.schedule(delayMs: 300) { [weak self] in
                guard let self else { return }
                if case .pending = self.favorites {
                    self.favorites = .skeleton
                }
            }
            defer { skeletonTask.cancel() }

            do {
                let list = try await self.service.myFavorites()
                guard !Task.isCancelled else { return }
                self.favorites = .loaded(list)
                let ids = Set(list.map(\.id))
                self.selectedFavorites = self.selectedFavorites.intersection(ids)
                self.similar = try? await self.service.similarSuggestion(for: list)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self.favorites = .failed
            }
        }
    }

    private func loadReviews() {
        reviewsTask?.cancel()
        reviewsTask = Task { [weak self] in
            guard let self else { return }
            defer { self.reviewsTask = nil }
            do {
                let list = try await self.service.myReviews()
                guard !Task.isCancelled else { return }
                self.reviews = list
                self.reviewsFailed = false
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self.reviewsFailed = true
            }
        }
    }
}

// MARK: - ACT-02 후기 쓰기·수정

enum ReviewPhase: Equatable, Sendable {
    case editing
    case submitting
    case done
    case failed
}

@MainActor
@Observable
final class WriteReviewViewModel {
    private(set) var application: CommonLoadState<ActivityApplication> = .pending
    private(set) var draft: ActivityReviewDraft
    private(set) var recordedPhotoCount: Int?
    private(set) var phase: ReviewPhase = .editing
    private(set) var isLoadingEditData: Bool = false
    private(set) var existingReviewLoadFailed: Bool = false
    private(set) var hasLoadedExistingReview: Bool

    let isEdit: Bool

    var canSubmit: Bool {
        application.dataOrNil != nil
            && draft.canSubmit
            && !isLoadingEditData
            && (!isEdit || hasLoadedExistingReview)
    }

    @ObservationIgnored private let applicationId: String
    @ObservationIgnored private let reviewId: String?
    @ObservationIgnored private let service: any ActivityServiceProtocol
    @ObservationIgnored private let todayProvider: () -> Date
    @ObservationIgnored private var applicationTask: Task<Void, Never>?
    @ObservationIgnored private var recordedTask: Task<Void, Never>?
    @ObservationIgnored private var editLoadTask: Task<Void, Never>?
    @ObservationIgnored private var submitTask: Task<Void, Never>?

    init(
        applicationId: String,
        reviewId: String? = nil,
        preloadedReview: ActivityMyReview? = nil,
        service: any ActivityServiceProtocol = LiveActivityService(),
        today: @escaping () -> Date = { Date() },
        startImmediately: Bool = true
    ) {
        self.applicationId = applicationId
        self.reviewId = reviewId
        self.service = service
        self.todayProvider = today
        self.isEdit = reviewId != nil
        self.hasLoadedExistingReview = reviewId == nil || preloadedReview != nil

        if let preloadedReview {
            self.draft = ActivityReviewDraft(
                applicationId: applicationId,
                reviewId: preloadedReview.id,
                rating: preloadedReview.rating,
                text: preloadedReview.text,
                photos: preloadedReview.photos.map { .remote($0) }
            )
        } else {
            self.draft = ActivityReviewDraft(applicationId: applicationId, reviewId: reviewId)
        }

        if let reviewId, preloadedReview == nil || (preloadedReview?.photos.isEmpty ?? true) {
            self.isLoadingEditData = preloadedReview == nil
            if startImmediately {
                loadExistingReview(reviewId: reviewId, fillOnlyMissingPhotos: preloadedReview != nil)
            }
        }

        if startImmediately {
            loadApplication()
        }
    }

    deinit {
        applicationTask?.cancel()
        recordedTask?.cancel()
        editLoadTask?.cancel()
        submitTask?.cancel()
    }

    func retryApplication() {
        if application.isFailed {
            loadApplication()
        }
        if isEdit, existingReviewLoadFailed, !isLoadingEditData, let reviewId {
            existingReviewLoadFailed = false
            isLoadingEditData = true
            loadExistingReview(reviewId: reviewId, fillOnlyMissingPhotos: false)
        }
    }

    func setRating(_ rating: Int) {
        draft.rating = min(5, max(1, rating))
    }

    func setText(_ text: String) {
        draft.text = String(text.prefix(ReviewRules.maxLength))
    }

    func addLocalPhotoData(_ data: Data) {
        guard draft.photos.count < ReviewRules.photoMax else { return }
        draft.photos.append(.local(id: UUID(), data: data))
    }

    func removePhoto(id: String) {
        draft.photos.removeAll { $0.id == id }
    }

    func importRecordedPhotos() {
        recordedTask?.cancel()
        recordedTask = Task { [weak self] in
            guard let self else { return }
            defer { self.recordedTask = nil }
            guard let urls = try? await self.service.recordedPhotoURLs(applicationId: self.applicationId) else { return }
            guard !Task.isCancelled else { return }
            self.recordedPhotoCount = urls.count
            self.appendRemotePhotos(urls)
        }
    }

    func submit() {
        guard canSubmit,
              phase != .submitting,
              let app = application.dataOrNil else { return }
        let previous = phase
        phase = .submitting
        let currentDraft = draft

        submitTask = Task { [weak self] in
            guard let self else { return }
            defer { self.submitTask = nil }
            do {
                _ = try await self.service.submitReview(application: app, draft: currentDraft)
                guard !Task.isCancelled else {
                    if self.phase == .submitting { self.phase = previous }
                    return
                }
                self.phase = .done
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
        phase = .editing
    }

    func waitUntilIdle() async {
        while applicationTask != nil || recordedTask != nil || editLoadTask != nil || submitTask != nil {
            if let task = applicationTask { await task.value }
            if let task = recordedTask { await task.value }
            if let task = editLoadTask { await task.value }
            if let task = submitTask { await task.value }
        }
    }

    private func appendRemotePhotos(_ urls: [URL]) {
        var existingRemote = Set(draft.photos.compactMap(\.remoteURL))
        for url in urls {
            guard draft.photos.count < ReviewRules.photoMax else { break }
            if existingRemote.insert(url).inserted {
                draft.photos.append(.remote(url))
            }
        }
    }

    private func loadApplication() {
        applicationTask?.cancel()
        application = .pending
        applicationTask = Task { [weak self] in
            guard let self else { return }
            defer { self.applicationTask = nil }
            let skeletonTask = CommonSkeletonTimer.schedule(delayMs: 300) { [weak self] in
                guard let self else { return }
                if case .pending = self.application {
                    self.application = .skeleton
                }
            }
            defer { skeletonTask.cancel() }

            do {
                guard let loaded = try await self.service.application(id: self.applicationId) else {
                    if !Task.isCancelled { self.application = .failed }
                    return
                }
                guard !Task.isCancelled else { return }
                self.application = .loaded(loaded)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self.application = .failed
            }
        }
    }

    private func loadExistingReview(reviewId: String, fillOnlyMissingPhotos: Bool) {
        editLoadTask?.cancel()
        editLoadTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isLoadingEditData = false
                self.editLoadTask = nil
            }
            do {
                let list = try await self.service.myReviews()
                guard !Task.isCancelled else { return }
                if let matched = list.first(where: { $0.id == reviewId }) {
                    if fillOnlyMissingPhotos {
                        if self.draft.photos.isEmpty && !matched.photos.isEmpty {
                            self.draft.photos = matched.photos.map { .remote($0) }
                        }
                    } else {
                        self.draft = ActivityReviewDraft(
                            applicationId: self.applicationId,
                            reviewId: matched.id,
                            rating: matched.rating,
                            text: matched.text,
                            photos: matched.photos.map { .remote($0) }
                        )
                    }
                    self.hasLoadedExistingReview = true
                    self.existingReviewLoadFailed = false
                } else if !fillOnlyMissingPhotos {
                    self.existingReviewLoadFailed = true
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                if !fillOnlyMissingPhotos {
                    self.existingReviewLoadFailed = true
                }
            }
        }
    }
}
