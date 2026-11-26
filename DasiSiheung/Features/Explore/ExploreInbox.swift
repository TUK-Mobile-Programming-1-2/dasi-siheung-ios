import SwiftUI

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

struct ExploreInbox: View {
    @Environment(ExploreState.self) private var state
    var body: some View {
        RemoteExploreContent(load: {
            try await state.api.all(id: \NotificationDTO.id) { Endpoints.notifications(page: $0, size: $1) }
        }) { rows in InboxRows(model: ExploreInboxModel(rows)) }
        .navigationTitle("알림함")
    }
}

private struct InboxRows: View {
    @Environment(ExploreState.self) private var state
    @State var model: ExploreInboxModel
    var body: some View {
        List {
            if model.items.isEmpty { Text("새로운 알림이 없어요") }
            ForEach(model.items, id: \.id) { item in
                Button {
                    Task {
                        do {
                            try await model.mark(item.id) {
                                _ = try await state.api.send(Endpoints.markNotificationRead(notificationId: item.id))
                            }
                            if let id = item.applicationId { state.push(.application(id)) }
                        } catch { state.show(error.localizedDescription) }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(item.title).fontWeight(item.read ? .regular : .bold)
                        Text(item.body).foregroundStyle(.secondary)
                        Text(ExploreDate.ago(item.createdAt)).font(.caption)
                    }.padding(.vertical, 4)
                }.listRowBackground(item.read ? DsColor.bg : DsColor.pointTint)
            }
        }.disabled(model.writing)
            .toolbar {
                Button("모두 읽음") {
                    Task {
                        do {
                            try await model.mark(nil) {
                                _ = try await state.api.send(Endpoints.markAllNotificationsRead())
                            }
                        } catch { state.show(error.localizedDescription) }
                    }
                }.disabled(model.writing || !model.items.contains(where: { !$0.read }))
            }
    }
}
