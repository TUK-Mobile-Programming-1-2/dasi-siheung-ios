import Foundation
import Observation

@MainActor @Observable
final class ExploreInboxModel {
    private(set) var items: [NotificationDTO]
    private(set) var writing = false
    init(_ items: [NotificationDTO]) { self.items = items }

    /// Serialize single/all writes so a failed read-all cannot roll back a later tap.
    func mark(_ id: Int64?, save: () async throws -> Void) async throws {
        guard !writing else { return }
        let pending = Set(items.filter { !$0.read && (id == nil || $0.id == id) }.map(\.id))
        guard !pending.isEmpty else { return }
        writing = true
        defer { writing = false }
        for index in items.indices where pending.contains(items[index].id) { items[index].read = true }
        do { try await save() } catch {
            for index in items.indices where pending.contains(items[index].id) { items[index].read = false }
            throw error
        }
    }
}
