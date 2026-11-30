import Foundation
import Observation

protocol UnreadCountServicing: Sendable {
    func fetchUnreadCount() async throws -> Int
}

struct LiveUnreadCountService: UnreadCountServicing {
    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func fetchUnreadCount() async throws -> Int {
        let dto = try await client.send(Endpoints.unreadCount())
        return max(0, Int(dto.count))
    }
}

/// Polls total unread chat message count while the app is in the foreground.
@MainActor
@Observable
final class UnreadBadgeStore {
    private(set) var count: Int = 0
    private let service: any UnreadCountServicing
    private let pollInterval: Duration

    init(
        service: any UnreadCountServicing = LiveUnreadCountService(),
        pollInterval: Duration = .seconds(10)
    ) {
        self.service = service
        self.pollInterval = pollInterval
    }

    func refresh() async {
        do {
            let fetched = try await service.fetchUnreadCount()
            count = max(0, fetched)
        } catch is CancellationError {
            return
        } catch {
            // Preserve the last known count on transient errors to avoid badge flicker.
        }
    }

    func pollLoop() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: pollInterval)
        }
    }
}
