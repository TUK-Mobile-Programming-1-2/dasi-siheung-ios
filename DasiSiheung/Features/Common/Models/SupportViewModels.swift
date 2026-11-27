import Foundation
import Observation

// MARK: - ReportViewModel

@MainActor
@Observable
final class ReportViewModel {
    static let detailMaxLength = 1000

    let target: CommonReportTarget
    let reasons: [CommonReportReason]
    private let service: any CommonSupportServiceProtocol

    var selectedReasonIndex: Int = 0
    var detail: String = ""
    private(set) var phase: CommonReportPhase = .editing

    var reasonsAvailable: Bool {
        !reasons.isEmpty
    }

    var canSubmit: Bool {
        reasonsAvailable
            && !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && phase == .editing
    }

    init(
        target: CommonReportTarget,
        service: any CommonSupportServiceProtocol = LiveSupportService()
    ) {
        self.target = target
        self.service = service
        self.reasons = service.reportReasons(for: target.kind)
    }

    func selectReason(_ index: Int) {
        guard reasons.indices.contains(index) else { return }
        selectedReasonIndex = index
    }

    func onDetail(_ value: String) {
        detail = String(value.prefix(Self.detailMaxLength))
    }

    func submit() async {
        guard phase != .sending else { return }
        guard reasons.indices.contains(selectedReasonIndex) else {
            phase = .failed
            return
        }
        let trimmed = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let reason = reasons[selectedReasonIndex]
        phase = .sending
        do {
            try await service.report(target: target, reason: reason.code, detail: trimmed)
            phase = .done
        } catch is CancellationError {
            phase = .editing
        } catch {
            phase = .failed
        }
    }

    func backToEditing() {
        phase = .editing
    }
}

// MARK: - PhotoRecordViewModel

@MainActor
@Observable
final class PhotoRecordViewModel {
    enum Phase: Equatable, Sendable {
        case editing
        case saving
        case saved
        case failed
    }

    static let photoMax = 10

    let applicationId: String
    private let service: any PhotoRecordServiceProtocol

    var tab: Int = 0
    private(set) var before: [LocalPickedPhoto] = []
    private(set) var after: [LocalPickedPhoto] = []
    private(set) var uploadedBefore: [RecordedPhoto] = []
    private(set) var uploadedAfter: [RecordedPhoto] = []
    private(set) var loadingUploaded: Bool = false
    private(set) var phase: Phase = .editing
    var errorMessage: String?

    var currentLocal: [LocalPickedPhoto] {
        tab == 0 ? before : after
    }

    var currentUploaded: [RecordedPhoto] {
        tab == 0 ? uploadedBefore : uploadedAfter
    }

    var currentTotalCount: Int {
        currentUploaded.count + currentLocal.count
    }

    var hasPendingLocalPhotos: Bool {
        !before.isEmpty || !after.isEmpty
    }

    init(
        applicationId: String,
        service: any PhotoRecordServiceProtocol = LivePhotoRecordService()
    ) {
        self.applicationId = applicationId
        self.service = service
    }

    func selectTab(_ index: Int) {
        tab = index
    }

    func consumeError() {
        errorMessage = nil
    }

    func loadUploaded() async {
        guard !applicationId.isEmpty else { return }
        loadingUploaded = true
        defer { loadingUploaded = false }

        do {
            let list = try await service.list(applicationId: applicationId)
            uploadedBefore = list.filter { $0.phase == .before }
            uploadedAfter = list.filter { $0.phase == .after }
        } catch {
            // Keep existing list on transient load error.
        }
    }

    func add(_ items: [LocalPickedPhoto]) {
        guard phase != .saving else { return }
        if tab == 0 {
            let room = max(0, Self.photoMax - uploadedBefore.count)
            before = deduplicated(before + items, limit: room)
        } else {
            let room = max(0, Self.photoMax - uploadedAfter.count)
            after = deduplicated(after + items, limit: room)
        }
    }

    func remove(id: String) {
        guard phase != .saving else { return }
        if tab == 0 {
            before.removeAll { $0.id == id }
        } else {
            after.removeAll { $0.id == id }
        }
    }

    func deleteUploaded(photoId: Int64) async {
        guard !applicationId.isEmpty, phase != .saving else { return }
        do {
            try await service.delete(applicationId: applicationId, photoId: photoId)
            await refreshUploadedQuietly()
        } catch is CancellationError {
            return
        } catch let error as APIError where error.status == 403 || error.body?.code == "NOT_PHOTO_UPLOADER" {
            errorMessage = "본인이 올린 사진만 삭제할 수 있어요."
        } catch {
            errorMessage = "사진을 삭제하지 못했어요. 잠시 뒤 다시 시도해 주세요."
        }
    }

    /// BEFORE 업로드 완료 시 즉시 `before`를 비우고 AFTER로 진행한다. 실패한 시점만 남아 "다시 올리기" 시 중복 전송하지 않는다.
    func save() async {
        guard phase != .saving, (!before.isEmpty || !after.isEmpty) else { return }
        phase = .saving
        errorMessage = nil

        do {
            if !before.isEmpty {
                let batch = before.map(\.data)
                try await service.upload(applicationId: applicationId, phase: .before, photos: batch)
                before.removeAll()
            }
            if !after.isEmpty {
                let batch = after.map(\.data)
                try await service.upload(applicationId: applicationId, phase: .after, photos: batch)
                after.removeAll()
            }
            await refreshUploadedQuietly()
            phase = .saved
            errorMessage = nil
        } catch is CancellationError {
            phase = .editing
        } catch {
            await refreshUploadedQuietly()
            phase = .failed
            errorMessage = Self.photoUploadErrorMessage(error)
        }
    }

    func backToEditing() {
        phase = .editing
        errorMessage = nil
    }

    private func refreshUploadedQuietly() async {
        guard !applicationId.isEmpty else { return }
        if let list = try? await service.list(applicationId: applicationId) {
            uploadedBefore = list.filter { $0.phase == .before }
            uploadedAfter = list.filter { $0.phase == .after }
        }
    }

    private func deduplicated(_ items: [LocalPickedPhoto], limit: Int) -> [LocalPickedPhoto] {
        var seen = Set<String>()
        var result: [LocalPickedPhoto] = []
        for item in items where seen.insert(item.id).inserted {
            result.append(item)
            if result.count >= limit { break }
        }
        return result
    }

    static func photoUploadErrorMessage(_ error: Error?) -> String {
        if let apiError = error as? APIError {
            let code = apiError.body?.code
            let rawMsg = apiError.body?.message?.trimmingCharacters(in: .whitespacesAndNewlines)
            let serverMessage = (rawMsg?.isEmpty == false) ? rawMsg : nil
            switch code {
            case "ACTIVITY_PHOTO_NOT_ALLOWED":
                return serverMessage ?? "이용 전 사진은 시작 하루 전~종료일, 이용 후 사진은 시작일~종료 7일 뒤에만 올릴 수 있어요."
            case "ACTIVITY_PHOTO_LIMIT_EXCEEDED":
                return serverMessage ?? "이용 전·후 사진은 각각 최대 \(photoMax)장까지 올릴 수 있어요."
            case "FILE_TOO_LARGE", "UNSUPPORTED_FILE_TYPE", "INVALID_FILE_TYPE", "FILE_REQUIRED":
                return "사진은 JPG·PNG·WEBP 형식으로 한 장당 10MB 이하만 올릴 수 있어요."
            default:
                if apiError.status == 413 {
                    return "사진은 JPG·PNG·WEBP 형식으로 한 장당 10MB 이하만 올릴 수 있어요."
                }
                if apiError.status == 401 {
                    return "로그인 상태를 갱신했어요. '다시 올리기'를 한 번 더 눌러 주세요."
                }
                if let serverMessage {
                    return serverMessage
                }
            }
        }
        return "실패한 사진은 다시 올릴 수 있어요.\n원본 사진은 지우지 말고 다시 시도해 주세요."
    }
}

// MARK: - NoticesViewModel & NoticeDetailViewModel

@MainActor
@Observable
final class NoticesViewModel {
    private let service: any CommonSupportServiceProtocol
    private(set) var state: CommonLoadState<[CommonNotice]> = .pending

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var skeletonTask: Task<Void, Never>?

    init(service: any CommonSupportServiceProtocol = LiveSupportService(), autoLoad: Bool = true) {
        self.service = service
        if autoLoad {
            load()
        }
    }

    deinit {
        loadTask?.cancel()
        skeletonTask?.cancel()
    }

    func load() {
        loadTask?.cancel()
        skeletonTask?.cancel()
        state = .pending
        skeletonTask = CommonSkeletonTimer.schedule { [weak self] in
            guard let self, case .pending = self.state else { return }
            self.state = .skeleton
        }
        loadTask = Task { [weak self] in
            await self?.performLoad()
        }
    }

    func retry() {
        if state.isFailed {
            load()
        }
    }

    func waitForLoad() async {
        await loadTask?.value
    }

    private func performLoad() async {
        defer { skeletonTask?.cancel() }
        do {
            let list = try await service.notices()
            guard !Task.isCancelled else { return }
            state = .loaded(list)
        } catch is CancellationError {
            return
        } catch {
            state = .failed
        }
    }
}

@MainActor
@Observable
final class NoticeDetailViewModel {
    let noticeId: String
    private let service: any CommonSupportServiceProtocol
    private(set) var state: CommonLoadState<CommonNotice?> = .pending

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var skeletonTask: Task<Void, Never>?

    init(
        noticeId: String,
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        autoLoad: Bool = true
    ) {
        self.noticeId = noticeId
        self.service = service
        if autoLoad {
            load()
        }
    }

    deinit {
        loadTask?.cancel()
        skeletonTask?.cancel()
    }

    func load() {
        loadTask?.cancel()
        skeletonTask?.cancel()
        state = .pending
        skeletonTask = CommonSkeletonTimer.schedule { [weak self] in
            guard let self, case .pending = self.state else { return }
            self.state = .skeleton
        }
        loadTask = Task { [weak self] in
            await self?.performLoad()
        }
    }

    func retry() {
        if state.isFailed {
            load()
        }
    }

    func waitForLoad() async {
        await loadTask?.value
    }

    private func performLoad() async {
        defer { skeletonTask?.cancel() }
        do {
            let item = try await service.notice(id: noticeId)
            guard !Task.isCancelled else { return }
            if let item, item.id == noticeId {
                state = .loaded(item)
            } else {
                state = .loaded(nil)
            }
        } catch is CancellationError {
            return
        } catch {
            state = .failed
        }
    }
}

// MARK: - FaqViewModel

@MainActor
@Observable
final class FaqViewModel {
    static let preparingMessage = "자주 묻는 질문은 아직 준비 중이에요."

    private let service: any CommonSupportServiceProtocol
    private(set) var state: CommonLoadState<[CommonFaq]> = .pending

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var skeletonTask: Task<Void, Never>?

    init(service: any CommonSupportServiceProtocol = LiveSupportService(), autoLoad: Bool = true) {
        self.service = service
        if autoLoad {
            reload()
        }
    }

    deinit {
        loadTask?.cancel()
        skeletonTask?.cancel()
    }

    func reload() {
        loadTask?.cancel()
        skeletonTask?.cancel()
        state = .pending
        skeletonTask = CommonSkeletonTimer.schedule { [weak self] in
            guard let self, case .pending = self.state else { return }
            self.state = .skeleton
        }
        loadTask = Task { [weak self] in
            await self?.performLoad()
        }
    }

    func waitForLoad() async {
        await loadTask?.value
    }

    private func performLoad() async {
        defer { skeletonTask?.cancel() }
        do {
            let list = try await service.faqs()
            guard !Task.isCancelled else { return }
            state = .loaded(list)
        } catch is CancellationError {
            return
        } catch {
            state = .failed
        }
    }
}

// MARK: - MyReportsViewModel & MyReportDetailViewModel

@MainActor
@Observable
final class MyReportsViewModel {
    private let service: any CommonSupportServiceProtocol
    private(set) var state: CommonLoadState<[CommonMyReport]> = .pending

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var skeletonTask: Task<Void, Never>?

    init(service: any CommonSupportServiceProtocol = LiveSupportService(), autoLoad: Bool = true) {
        self.service = service
        if autoLoad {
            reload()
        }
    }

    deinit {
        loadTask?.cancel()
        skeletonTask?.cancel()
    }

    func reload() {
        loadTask?.cancel()
        skeletonTask?.cancel()
        state = .pending
        skeletonTask = CommonSkeletonTimer.schedule { [weak self] in
            guard let self, case .pending = self.state else { return }
            self.state = .skeleton
        }
        loadTask = Task { [weak self] in
            await self?.performLoad()
        }
    }

    func waitForLoad() async {
        await loadTask?.value
    }

    private func performLoad() async {
        defer { skeletonTask?.cancel() }
        do {
            let list = try await service.myReports()
            guard !Task.isCancelled else { return }
            state = .loaded(list)
        } catch is CancellationError {
            return
        } catch {
            state = .failed
        }
    }
}

@MainActor
@Observable
final class MyReportDetailViewModel {
    let reportId: String
    private let service: any CommonSupportServiceProtocol
    private(set) var state: CommonLoadState<CommonMyReport?> = .pending

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var skeletonTask: Task<Void, Never>?

    init(
        reportId: String,
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        autoLoad: Bool = true
    ) {
        self.reportId = reportId
        self.service = service
        if autoLoad {
            reload()
        }
    }

    deinit {
        loadTask?.cancel()
        skeletonTask?.cancel()
    }

    func reload() {
        loadTask?.cancel()
        skeletonTask?.cancel()
        state = .pending
        skeletonTask = CommonSkeletonTimer.schedule { [weak self] in
            guard let self, case .pending = self.state else { return }
            self.state = .skeleton
        }
        loadTask = Task { [weak self] in
            await self?.performLoad()
        }
    }

    func waitForLoad() async {
        await loadTask?.value
    }

    private func performLoad() async {
        defer { skeletonTask?.cancel() }
        do {
            let list = try await service.myReports()
            guard !Task.isCancelled else { return }
            state = .loaded(list.first { $0.id == reportId })
        } catch is CancellationError {
            return
        } catch {
            state = .failed
        }
    }
}

// MARK: - BlockedUsersViewModel

@MainActor
@Observable
final class BlockedUsersViewModel {
    private let service: any CommonSupportServiceProtocol
    private(set) var state: CommonLoadState<[CommonBlockedUser]> = .pending
    private(set) var busy: Bool = false

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var skeletonTask: Task<Void, Never>?

    init(service: any CommonSupportServiceProtocol = LiveSupportService(), autoLoad: Bool = true) {
        self.service = service
        if autoLoad {
            reload()
        }
    }

    deinit {
        loadTask?.cancel()
        skeletonTask?.cancel()
    }

    func reload() {
        loadTask?.cancel()
        skeletonTask?.cancel()
        state = .pending
        skeletonTask = CommonSkeletonTimer.schedule { [weak self] in
            guard let self, case .pending = self.state else { return }
            self.state = .skeleton
        }
        loadTask = Task { [weak self] in
            await self?.performLoad()
        }
    }

    func retry() {
        if state.isFailed {
            reload()
        }
    }

    func waitForLoad() async {
        await loadTask?.value
    }

    func unblock(memberId: Int64) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        _ = try? await service.unblock(memberId: memberId)
        reload()
        await waitForLoad()
    }

    private func performLoad() async {
        defer { skeletonTask?.cancel() }
        do {
            let list = try await service.blockedUsers()
            guard !Task.isCancelled else { return }
            state = .loaded(list)
        } catch is CancellationError {
            return
        } catch {
            state = .failed
        }
    }
}

// MARK: - InquiryViewModel (2-Step Safe Submission)

@MainActor
@Observable
final class InquiryViewModel {
    static let contentMaxLength = 1000
    static let photoMaxCount = 3
    private static let storageKeyPrefix = "pending_inquiry_upload_v1_"

    private let service: any CommonSupportServiceProtocol
    private let defaults: UserDefaults
    private var ownerId: Int64?

    private(set) var busy: Bool = false
    private(set) var pending: PendingInquiryUpload?

    init(
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        ownerId: Int64? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.service = service
        self.defaults = defaults
        self.ownerId = ownerId
        self.pending = Self.loadPending(for: ownerId, defaults: defaults)
    }

    func updateOwnerId(_ newOwnerId: Int64?) {
        if let previousOwner = ownerId, previousOwner != newOwnerId {
            Self.clearStoredPending(for: previousOwner, defaults: defaults)
            pending = nil
        }
        ownerId = newOwnerId
        if let newOwnerId {
            if let existing = pending, existing.receipt.ownerId != newOwnerId {
                pending = nil
            }
            if pending == nil {
                pending = Self.loadPending(for: newOwnerId, defaults: defaults)
            }
        } else {
            pending = nil
        }
    }

    func syncOwnerFromSession() async {
        let sessionMemberId = await APIClient.shared.snapshot.identity?.memberID
        updateOwnerId(sessionMemberId)
    }

    func finishAcceptedInquiry(onDone: () -> Void) {
        guard !busy, let draft = pending, let ownerId, draft.receipt.ownerId == ownerId else {
            return
        }
        rememberPending(nil, ownerId: ownerId)
        onDone()
    }

    func send(
        type: String,
        content: String,
        photosData: [Data],
        onSent: @escaping () -> Void,
        onFailed: @escaping (String) -> Void
    ) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        if let draft = pending, ownerId == nil || draft.receipt.ownerId != ownerId {
            rememberPending(nil, ownerId: draft.receipt.ownerId)
        }

        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            var activeDraft = pending
            if activeDraft == nil {
                let cappedPhotos = Array(photosData.prefix(Self.photoMaxCount))
                let receipt = try await service.createInquiry(
                    type: type,
                    content: trimmed,
                    photoCount: cappedPhotos.count
                )
                if ownerId == nil {
                    ownerId = receipt.ownerId
                }
                let created = PendingInquiryUpload(
                    receipt: receipt,
                    type: type,
                    content: trimmed,
                    photosData: cappedPhotos
                )
                rememberPending(created, ownerId: receipt.ownerId)
                activeDraft = created
            }

            guard let draft = activeDraft else { return }
            try await service.uploadInquiryPhotos(receipt: draft.receipt, photosData: draft.photosData)
            rememberPending(nil, ownerId: draft.receipt.ownerId)
            onSent()
        } catch is CancellationError {
            return
        } catch let error as SupportServiceError where error == .invalidPhotoCount {
            if pending != nil {
                onFailed("문의는 접수됐지만 사진을 확인하지 못했어요. 사진 다시 보내기를 눌러 주세요.")
            } else {
                onFailed("사진은 JPG·PNG·WEBP 형식으로 한 장당 10MB, 최대 3장까지 보낼 수 있어요.")
            }
        } catch let error as APIError where error.status == 413 || ["FILE_TOO_LARGE", "UNSUPPORTED_FILE_TYPE", "INVALID_FILE_TYPE"].contains(error.body?.code ?? "") {
            if pending != nil {
                onFailed("문의는 접수됐지만 사진을 확인하지 못했어요. 사진 다시 보내기를 눌러 주세요.")
            } else {
                onFailed("사진은 JPG·PNG·WEBP 형식으로 한 장당 10MB, 최대 3장까지 보낼 수 있어요.")
            }
        } catch {
            if pending != nil {
                onFailed("문의는 접수됐지만 사진을 확인하지 못했어요. 사진 다시 보내기를 눌러 주세요.")
            } else {
                onFailed("문의를 보내지 못했어요. 내용을 유지했으니 다시 시도해 주세요.")
            }
        }
    }

    private func rememberPending(_ value: PendingInquiryUpload?, ownerId: Int64) {
        pending = value
        if let value {
            if let data = try? JSONEncoder().encode(value) {
                defaults.set(data, forKey: Self.storageKeyPrefix + String(ownerId))
            }
        } else {
            Self.clearStoredPending(for: ownerId, defaults: defaults)
        }
    }

    private static func loadPending(for ownerId: Int64?, defaults: UserDefaults) -> PendingInquiryUpload? {
        guard let ownerId else { return nil }
        let key = storageKeyPrefix + String(ownerId)
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(PendingInquiryUpload.self, from: data),
              decoded.receipt.ownerId == ownerId else {
            return nil
        }
        return decoded
    }

    private static func clearStoredPending(for ownerId: Int64, defaults: UserDefaults) {
        defaults.removeObject(forKey: storageKeyPrefix + String(ownerId))
    }
}

// MARK: - InquiryHistoryViewModel

@MainActor
@Observable
final class InquiryHistoryViewModel {
    private let service: any CommonSupportServiceProtocol
    let detailId: Int64?

    private(set) var listState: CommonLoadState<[InquiryHistoryEntry]> = .pending
    private(set) var detailState: CommonLoadState<InquiryHistoryEntry?> = .pending

    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var skeletonTask: Task<Void, Never>?

    init(
        detailId: Int64? = nil,
        service: any CommonSupportServiceProtocol = LiveSupportService(),
        autoLoad: Bool = true
    ) {
        self.detailId = detailId
        self.service = service
        if autoLoad {
            load()
        }
    }

    deinit {
        loadTask?.cancel()
        skeletonTask?.cancel()
    }

    func load() {
        loadTask?.cancel()
        skeletonTask?.cancel()
        if detailId == nil {
            listState = .pending
            skeletonTask = CommonSkeletonTimer.schedule { [weak self] in
                guard let self, case .pending = self.listState else { return }
                self.listState = .skeleton
            }
        } else {
            detailState = .pending
            skeletonTask = CommonSkeletonTimer.schedule { [weak self] in
                guard let self, case .pending = self.detailState else { return }
                self.detailState = .skeleton
            }
        }
        loadTask = Task { [weak self] in
            await self?.performLoad()
        }
    }

    func retry() {
        if detailId == nil {
            if listState.isFailed { load() }
        } else {
            if detailState.isFailed { load() }
        }
    }

    func waitForLoad() async {
        await loadTask?.value
    }

    private func performLoad() async {
        defer { skeletonTask?.cancel() }
        if let detailId {
            guard detailId > 0 else {
                detailState = .loaded(nil)
                return
            }
            do {
                let response = try await service.inquiry(id: detailId)
                guard !Task.isCancelled else { return }
                if let response, response.id == detailId {
                    detailState = .loaded(Self.mapEntry(response, id: detailId))
                } else {
                    detailState = .loaded(nil)
                }
            } catch is CancellationError {
                return
            } catch {
                detailState = .failed
            }
        } else {
            do {
                let responses = try await service.myInquiries()
                guard !Task.isCancelled else { return }
                var seen = Set<Int64>()
                let entries: [InquiryHistoryEntry] = responses.compactMap { dto in
                    guard let id = dto.id, id > 0, seen.insert(id).inserted else { return nil }
                    return Self.mapEntry(dto, id: id)
                }
                listState = .loaded(entries)
            } catch is CancellationError {
                return
            } catch {
                listState = .failed
            }
        }
    }

    static func mapEntry(_ response: InquiryResponse, id: Int64) -> InquiryHistoryEntry {
        let status: String?
        switch response.status {
        case "WAITING": status = "답변 대기"
        case "ANSWERED": status = "답변 완료"
        default: status = nil
        }

        let createdDate = CommonFormatters.dayLabel(response.createdAt ?? "")
        let answeredDate = CommonFormatters.dayLabel(response.answeredAt ?? "")
        let answer = response.answer?.trimmingCharacters(in: .whitespacesAndNewlines)

        return InquiryHistoryEntry(
            id: id,
            category: commonInquiryTypeLabel(for: response.category),
            content: response.content ?? "",
            status: status,
            createdDate: createdDate.isEmpty ? nil : createdDate,
            answer: (answer?.isEmpty == false) ? response.answer : nil,
            answeredDate: answeredDate.isEmpty ? nil : answeredDate,
            photoCount: (response.photoCount ?? 0) > 0 ? response.photoCount : nil
        )
    }
}
