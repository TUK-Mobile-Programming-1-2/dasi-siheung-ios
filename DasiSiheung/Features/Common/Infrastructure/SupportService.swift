import Foundation

protocol CommonSupportServiceProtocol: Sendable {
    func reportReasons(for kind: String) -> [CommonReportReason]
    func report(target: CommonReportTarget, reason: String, detail: String) async throws
    func myReports() async throws -> [CommonMyReport]
    func blockedUsers() async throws -> [CommonBlockedUser]
    func unblock(memberId: Int64) async throws
    func notices() async throws -> [CommonNotice]
    func notice(id: String) async throws -> CommonNotice?
    func faqs() async throws -> [CommonFaq]
    func createInquiry(type: String, content: String, photoCount: Int) async throws -> InquiryReceipt
    func uploadInquiryPhotos(receipt: InquiryReceipt, photosData: [Data]) async throws
    func myInquiries() async throws -> [InquiryResponse]
    func inquiry(id: Int64) async throws -> InquiryResponse?
    func currentMemberId() async -> Int64?
}

enum SupportServiceError: Error, Equatable, Sendable {
    case invalidTarget
    case invalidInput
    case invalidPhotoCount
    case partialPhotoMismatch
    case invalidResponse
    case unauthenticated
}

protocol InquiryTransportProtocol: Sendable {
    func currentMemberId() async -> Int64?
    func createInquiry(category: String, content: String) async throws -> InquiryResponse
    func inquiryDetail(id: Int64) async throws -> InquiryResponse
    func addInquiryPhotos(id: Int64, photos: [Data]) async throws -> InquiryResponse
    func myInquiries() async throws -> [InquiryResponse]
}

struct LiveInquiryTransport: InquiryTransportProtocol {
    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func currentMemberId() async -> Int64? {
        await client.snapshot.identity?.memberID
    }

    func createInquiry(category: String, content: String) async throws -> InquiryResponse {
        try await client.send(
            Endpoints.createInquiry(body: InquiryRequest(category: category, content: content))
        )
    }

    func inquiryDetail(id: Int64) async throws -> InquiryResponse {
        try await client.send(Endpoints.inquiry(id: id))
    }

    func addInquiryPhotos(id: Int64, photos: [Data]) async throws -> InquiryResponse {
        let endpoint = try Endpoints.addInquiryPhotos(id: id, photos: photos)
        return try await client.send(endpoint)
    }

    func myInquiries() async throws -> [InquiryResponse] {
        try await client.fetchAllPages(id: \.id) { page, size in
            Endpoints.myInquiries(page: page, size: size)
        }
    }
}

struct LiveSupportService: CommonSupportServiceProtocol {
    private static let noticeTag = "공지"
    static let maxInquiryPhotos = 3

    private let client: APIClient
    private let inquiryTransport: any InquiryTransportProtocol

    init(client: APIClient = .shared, inquiryTransport: (any InquiryTransportProtocol)? = nil) {
        self.client = client
        self.inquiryTransport = inquiryTransport ?? LiveInquiryTransport(client: client)
    }

    func currentMemberId() async -> Int64? {
        await inquiryTransport.currentMemberId()
    }

    func reportReasons(for kind: String) -> [CommonReportReason] {
        CommonReportCatalog.reportReasons(for: kind)
    }

    func report(target: CommonReportTarget, reason: String, detail: String) async throws {
        guard let targetType = CommonReportCatalog.targetType(for: target.kind),
              let targetId = Int64(target.id),
              targetId > 0 else {
            throw SupportServiceError.invalidTarget
        }
        let trimmedDetail = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = ReportRequest(
            targetType: targetType,
            targetId: targetId,
            reason: reason,
            detail: trimmedDetail.isEmpty ? nil : trimmedDetail
        )
        let endpoint = try Endpoints.report(request: request, photos: [])
        _ = try await client.send(endpoint)
    }

    func myReports() async throws -> [CommonMyReport] {
        let rows = try await client.fetchAllPages(id: \.id) { page, size in
            Endpoints.myReports(status: nil, page: page, size: size)
        }
        return rows.map(CommonReportCatalog.mapMyReport)
    }

    func blockedUsers() async throws -> [CommonBlockedUser] {
        try await ServerBlockListStore.shared.all()
    }

    func unblock(memberId: Int64) async throws {
        try await ServerBlockListStore.shared.unblock(memberId: memberId)
    }

    func notices() async throws -> [CommonNotice] {
        let posts = try await client.fetchAllPages(id: \.id) { page, size in
            Endpoints.posts(category: "NOTICE", page: page, size: size)
        }
        return posts.map { dto in
            CommonNotice(
                id: String(dto.id),
                tag: Self.noticeTag,
                title: dto.title,
                date: CommonFormatters.dotDate(dto.createdAt),
                body: []
            )
        }
    }

    func notice(id: String) async throws -> CommonNotice? {
        guard let postId = Int64(id), postId > 0 else { return nil }
        do {
            let post = try await client.send(Endpoints.post(id: postId))
            guard post.category == "NOTICE" else { return nil }
            let paragraphs = post.content
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return CommonNotice(
                id: String(post.id),
                tag: Self.noticeTag,
                title: post.title,
                date: CommonFormatters.dotDate(post.createdAt),
                body: paragraphs
            )
        } catch let error as APIError where error.status == 404 {
            return nil
        }
    }

    func faqs() async throws -> [CommonFaq] {
        let dtos = try await client.send(Endpoints.faqs())
        return dtos.compactMap { dto in
            guard let question = dto.question?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !question.isEmpty else {
                return nil
            }
            return CommonFaq(
                id: dto.id,
                question: question,
                answer: dto.answer ?? "",
                category: dto.category
            )
        }
    }

    func createInquiry(type: String, content: String, photoCount: Int) async throws -> InquiryReceipt {
        guard let ownerId = await inquiryTransport.currentMemberId() else {
            throw SupportServiceError.unauthenticated
        }
        let category = try commonInquiryCategory(for: type)
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 1000 else {
            throw SupportServiceError.invalidInput
        }
        guard (0...Self.maxInquiryPhotos).contains(photoCount) else {
            throw SupportServiceError.invalidPhotoCount
        }
        let response = try await inquiryTransport.createInquiry(category: category, content: trimmed)
        guard let id = response.id, id > 0 else {
            throw SupportServiceError.invalidResponse
        }
        return InquiryReceipt(id: id, ownerId: ownerId)
    }

    func uploadInquiryPhotos(receipt: InquiryReceipt, photosData: [Data]) async throws {
        guard let ownerId = await inquiryTransport.currentMemberId(),
              receipt.ownerId == ownerId,
              receipt.id > 0 else {
            throw SupportServiceError.unauthenticated
        }
        guard photosData.count <= Self.maxInquiryPhotos else {
            throw SupportServiceError.invalidPhotoCount
        }
        if photosData.isEmpty {
            return
        }

        let current = try await inquiryTransport.inquiryDetail(id: receipt.id)
        guard current.id == receipt.id else {
            throw SupportServiceError.invalidResponse
        }
        let existingCount = current.photoCount ?? 0
        if existingCount == photosData.count {
            return
        }
        if existingCount != 0 {
            throw SupportServiceError.partialPhotoMismatch
        }

        let uploaded = try await inquiryTransport.addInquiryPhotos(id: receipt.id, photos: photosData)
        guard uploaded.id == receipt.id, uploaded.photoCount == photosData.count else {
            throw SupportServiceError.invalidResponse
        }
    }

    func myInquiries() async throws -> [InquiryResponse] {
        try await inquiryTransport.myInquiries()
    }

    func inquiry(id: Int64) async throws -> InquiryResponse? {
        guard id > 0 else { return nil }
        do {
            let response = try await inquiryTransport.inquiryDetail(id: id)
            guard response.id == id else {
                throw SupportServiceError.invalidResponse
            }
            return response
        } catch let error as APIError where error.status == 404 {
            return nil
        }
    }
}

// MARK: - Photo Record Service

protocol PhotoRecordServiceProtocol: Sendable {
    func list(applicationId: String) async throws -> [RecordedPhoto]
    func upload(applicationId: String, phase: ActivityPhotoPhase, photos: [Data]) async throws
    func delete(applicationId: String, photoId: Int64) async throws
}

struct LivePhotoRecordService: PhotoRecordServiceProtocol {
    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func list(applicationId: String) async throws -> [RecordedPhoto] {
        guard let appId = Int64(applicationId), appId > 0 else { return [] }
        let dtos = try await client.send(Endpoints.activityPhotos(id: appId))
        return dtos.compactMap { dto in
            guard let phase = ActivityPhotoPhase(rawValue: dto.phase),
                  let url = CommonFormatters.resolveImageURL(dto.url) else {
                return nil
            }
            return RecordedPhoto(
                id: dto.id,
                phase: phase,
                url: url,
                uploaderName: dto.uploaderName,
                createdAt: CommonFormatters.dotDate(dto.createdAt)
            )
        }
    }

    func upload(applicationId: String, phase: ActivityPhotoPhase, photos: [Data]) async throws {
        guard let appId = Int64(applicationId), appId > 0 else {
            throw SupportServiceError.invalidTarget
        }
        let endpoint = try Endpoints.uploadActivityPhotos(id: appId, phase: phase.rawValue, photos: photos)
        _ = try await client.send(endpoint)
    }

    func delete(applicationId: String, photoId: Int64) async throws {
        guard let appId = Int64(applicationId), appId > 0 else {
            throw SupportServiceError.invalidTarget
        }
        _ = try await client.send(Endpoints.deleteActivityPhoto(id: appId, photoId: photoId))
    }
}
