import Foundation

extension Endpoints {
    static func me() -> Endpoint<MyProfileDTO> {
        return Endpoint(.get, "members/me")
    }

    static func updateMe(body: UpdateProfileRequest) -> Endpoint<MyProfileDTO> {
        return Endpoint(.patch, "members/me", body: .json(body))
    }

    static func changePassword(body: ChangePasswordRequest) -> Endpoint<EmptyResponse> {
        return Endpoint(.patch, "members/me/password", body: .json(body))
    }

    static func withdraw(body: WithdrawRequest) -> Endpoint<EmptyResponse> {
        return Endpoint(.post, "members/me/withdraw", body: .json(body))
    }

    static func myFavorites(page: Int = 0, size: Int = 100) -> Endpoint<Page<SpaceSummaryDTO>> {
        var query = APIQuery()
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "members/me/favorites", query: query)
    }

    static func myReviews(page: Int = 0, size: Int = 100) -> Endpoint<Page<ReviewDTO>> {
        var query = APIQuery()
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "members/me/reviews", query: query)
    }

    static func block(memberId: Int64) -> Endpoint<BlockedMemberDTO> {
        return Endpoint(.put, "members/me/blocks/\(memberId)")
    }

    static func unblock(memberId: Int64) -> Endpoint<EmptyResponse> {
        return Endpoint(.delete, "members/me/blocks/\(memberId)")
    }

    static func blocks(page: Int = 0, size: Int = 100) -> Endpoint<Page<BlockedMemberDTO>> {
        var query = APIQuery()
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "members/me/blocks", query: query)
    }

    static func deleteProfileImage() -> Endpoint<MyProfileDTO> {
        return Endpoint(.delete, "members/me/profile-image")
    }

    static func notificationSettings() -> Endpoint<NotificationSettingsBody> {
        return Endpoint(.get, "members/me/notification-settings")
    }

    static func updateNotificationSettings(body: NotificationSettingsBody) -> Endpoint<NotificationSettingsBody> {
        return Endpoint(.put, "members/me/notification-settings", body: .json(body))
    }

    static func uploadProfileImage(image: Data) throws -> Endpoint<MyProfileDTO> {
        let upload = try Multipart.photos([image], for: .profile)
        return Endpoint(.post, "members/me/profile-image", body: .multipart(upload))
    }

    static func myInquiries(page: Int = 0, size: Int = 20) -> Endpoint<Page<InquiryResponse>> {
        var query = APIQuery()
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "members/me/inquiries", query: query)
    }

    static func myReports(
        status: String? = nil,
        page: Int = 0,
        size: Int = 20
    ) -> Endpoint<Page<MyReportResponse>> {
        var query = APIQuery()
        query.add("status", status)
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "members/me/reports", query: query)
    }
}
