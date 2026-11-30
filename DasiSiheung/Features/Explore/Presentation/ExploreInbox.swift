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
    var onOpenItem: ((NotificationDTO) -> Void)? = nil
    @Environment(ExploreState.self) private var state

    var body: some View {
        RemoteExploreContent(load: {
            try await state.api.all(id: \NotificationDTO.id) { Endpoints.notifications(page: $0, size: $1) }
        }) { rows in
            InboxRows(model: ExploreInboxModel(rows), onOpenItem: onOpenItem)
        }
        .navigationTitle("알림")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

private struct InboxRows: View {
    @Environment(ExploreState.self) private var state
    @State var model: ExploreInboxModel
    var onOpenItem: ((NotificationDTO) -> Void)? = nil

    private var hasUnread: Bool {
        model.items.contains(where: { !$0.read })
    }

    var body: some View {
        Group {
            if model.items.isEmpty {
                DsStatusBody(
                    icon: .bell,
                    tint: DsColor.textSub,
                    background: DsColor.surface,
                    title: "새로운 알림이 없어요",
                    message: "신청 진행 상황이나 가격 제안 소식이 오면 여기에서 확인할 수 있어요."
                )
                .padding(.horizontal, DsSpace.gutter)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.items, id: \.id) { item in
                            inboxRow(item)
                        }
                    }
                }
                .dsScrollEdgeEffect(.all)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .toolbar {
            if hasUnread {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("모두 읽음") {
                        Task {
                            do {
                                try await model.mark(nil) {
                                    _ = try await state.api.send(Endpoints.markAllNotificationsRead())
                                }
                            } catch { state.show(error.localizedDescription, tone: .error) }
                        }
                    }
                    .dsTypography(DsType.captionStrong)
                    .foregroundStyle(model.writing ? DsColor.inactive : DsColor.pointText)
                    .disabled(model.writing)
                }
            }
        }
    }

    private func inboxRow(_ item: NotificationDTO) -> some View {
        Button {
            if !item.read {
                Task {
                    do {
                        try await model.mark(item.id) {
                            _ = try await state.api.send(Endpoints.markNotificationRead(notificationId: item.id))
                        }
                    } catch {
                        if !Task.isCancelled {
                            state.show(error.localizedDescription, tone: .error)
                        }
                    }
                }
            }
            if let onOpenItem {
                onOpenItem(item)
            } else if let id = item.applicationId {
                if item.type == "CHAT_MESSAGE" {
                    state.push(.chat(.application(id)))
                } else {
                    state.push(.application(id))
                }
            }
        } label: {
            VStack(spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(item.read ? DsColor.surface : DsColor.bg)
                            .frame(width: 40, height: 40)
                        DsIcon(icon(for: item.type), size: 20, color: DsColor.text)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(item.title.trimmed.isEmpty ? "신청 알림" : item.title)
                                .dsTypography(item.read ? DsType.body : DsType.labelBold)
                                .foregroundStyle(DsColor.text)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(ExploreDate.ago(item.createdAt))
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                        if !item.body.trimmed.isEmpty {
                            Text(item.body)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                .multilineTextAlignment(.leading)
                        }
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(item.read ? DsColor.bg : DsColor.surface)

                DsDivider()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
        .accessibilityElement(children: .combine)
        .accessibilityValue(item.read ? "" : "안 읽음")
    }

    private func icon(for type: String) -> DsIconName {
        switch type {
        case "APPLICATION_APPROVED": return .check
        case "APPLICATION_REJECTED", "APPLICATION_CLOSED": return .close
        case "REVIEW_REQUEST": return .star
        case "CHAT_MESSAGE": return .chat
        default: return .bell
        }
    }
}
