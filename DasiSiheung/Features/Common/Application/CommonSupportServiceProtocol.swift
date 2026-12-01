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
