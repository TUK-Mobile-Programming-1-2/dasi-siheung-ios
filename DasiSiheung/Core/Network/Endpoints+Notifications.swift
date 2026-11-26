import Foundation

extension Endpoints {
    static func notifications(
        unreadOnly: Bool? = nil,
        page: Int = 0,
        size: Int = 50
    ) -> Endpoint<Page<NotificationDTO>> {
        var query = APIQuery()
        query.add("unreadOnly", unreadOnly)
        query.add("page", page)
        query.add("size", size)
        return Endpoint(.get, "notifications", query: query)
    }

    static func unreadNotificationCount() -> Endpoint<UnreadCountDTO> {
        return Endpoint(.get, "notifications/unread-count")
    }

    static func markNotificationRead(notificationId: Int64) -> Endpoint<NotificationDTO> {
        return Endpoint(.post, "notifications/\(notificationId)/read")
    }

    static func markAllNotificationsRead() -> Endpoint<UnreadCountDTO> {
        return Endpoint(.post, "notifications/read-all")
    }
}
