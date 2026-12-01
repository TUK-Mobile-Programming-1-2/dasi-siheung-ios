import SwiftUI

struct ChatListView: View {
    private enum Route: Hashable {
        case room(String)
        case explore(CreatorRoute)
        case report(CommonReportTarget)
        case myReports
        case myReportDetail(String)
    }

    let role: AccountRole
    let onBrowseSpaces: () -> Void
    private let onOpenSpace: ((Int64) -> Void)?
    private let exploreRouter: AppState?
    private let service: any ChatServiceProtocol

    @Environment(\.scenePhase) private var scenePhase
    @State private var viewModel: ChatListViewModel
    @State private var path: [Route] = []
    @State private var explore: ExploreState?
    @State private var searching = false
    @State private var query = ""

    init(
        role: AccountRole,
        onBrowseSpaces: @escaping () -> Void = {},
        onOpenSpace: ((Int64) -> Void)? = nil,
        exploreRouter: AppState? = nil
    ) {
        self.role = role
        self.onBrowseSpaces = onBrowseSpaces
        self.onOpenSpace = onOpenSpace
        self.exploreRouter = exploreRouter
        let service = AppServices.chat
        self.service = service
        _viewModel = State(initialValue: ChatListViewModel(role: role, service: service))
    }

    init(
        role: AccountRole,
        service: any ChatServiceProtocol,
        onBrowseSpaces: @escaping () -> Void = {},
        onOpenSpace: ((Int64) -> Void)? = nil,
        exploreRouter: AppState? = nil
    ) {
        self.role = role
        self.onBrowseSpaces = onBrowseSpaces
        self.onOpenSpace = onOpenSpace
        self.exploreRouter = exploreRouter
        self.service = service
        _viewModel = State(initialValue: ChatListViewModel(role: role, service: service))
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                if searching {
                    DsSearchBar(
                        text: $query,
                        placeholder: "상대 이름·공간·메시지 검색",
                        onSearch: {},
                        onClose: {
                            searching = false
                            query = ""
                        }
                    )
                }
                filterChips
                contentBody
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DsColor.bg.ignoresSafeArea())
            .navigationTitle("채팅")
            .navigationBarTitleDisplayMode(.large)
            .toolbar(searching ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                if !searching {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            searching = true
                        } label: {
                            Label("검색", systemImage: "magnifyingglass")
                        }
                    }
                }
            }
            .dsToolbarMinimizeOnScroll()
            .navigationDestination(for: Route.self) { route in
                destinationView(for: route)
            }
            .onChange(of: path) { _, newPath in
                if newPath.isEmpty {
                    Task { await viewModel.refreshQuietly() }
                }
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                while !Task.isCancelled {
                    if path.isEmpty {
                        await viewModel.refreshQuietly()
                    }
                    try? await Task.sleep(for: .seconds(Int64(ChatListViewModel.pollIntervalSeconds)))
                }
            }
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DsSpace.sm) {
                ForEach(CommonChatFilter.allCases) { filter in
                    DsChip(filter.label, selected: viewModel.filter == filter) {
                        viewModel.setFilter(filter)
                    }
                }
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 8)
            .padding(.bottom, 8)
        }
    }

    @ViewBuilder
    private var contentBody: some View {
        switch viewModel.state {
        case .pending:
            Spacer()
        case .skeleton:
            VStack(spacing: 16) {
                ForEach(0..<5, id: \.self) { _ in
                    DsSkeletonListRow()
                }
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("불러오는 중")
        case .failed:
            DsErrorState(
                message: "연결 상태를 확인하고 다시 시도해 주세요.",
                title: "대화 목록을 불러오지 못했어요",
                onRetry: { viewModel.reload() }
            )
            .padding(.horizontal, DsSpace.gutter)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded(let conversations):
            let filtered = conversations.filtered(by: viewModel.filter).matching(query)
            let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if filtered.isEmpty && !trimmedQuery.isEmpty {
                DsStatusBody(
                    icon: .navChat,
                    tint: DsColor.point,
                    background: DsColor.pointTint,
                    title: "'\(trimmedQuery)' 검색 결과가 없어요",
                    message: "상대 이름, 공간 이름, 메시지 내용으로\n찾을 수 있어요."
                ) {
                    DsButton("검색어 지우기", style: .secondary) {
                        query = ""
                    }
                    .frame(maxWidth: 200)
                }
                .padding(.horizontal, DsSpace.gutter)
            } else if filtered.isEmpty {
                let empty = CommonRoleLabels.emptyChatText(for: role)
                DsStatusBody(
                    icon: .navChat,
                    tint: DsColor.point,
                    background: DsColor.pointTint,
                    title: empty.title,
                    message: empty.message
                ) {
                    if let action = empty.action {
                        DsButton(action, style: .secondary) {
                            onBrowseSpaces()
                        }
                        .frame(maxWidth: 200)
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filtered) { conversation in
                            ConversationRow(conversation: conversation) {
                                if role == .creator, exploreRouter != nil, let convID = Int64(conversation.id) {
                                    openExplore(.chat(.conversation(convID)))
                                } else {
                                    path.append(.room(conversation.id))
                                }
                            }
                        }
                    }
                }
                .dsScrollEdgeEffect(.all)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private func destinationView(for route: Route) -> some View {
        switch route {
        case .room(let id):
            ChatRoomView(
                conversationId: id,
                role: role,
                service: service,
                onBack: { popRoute() },
                onReport: { target in path.append(.report(target)) },
                onOpenSpace: onOpenSpace ?? (exploreRouter == nil ? nil : { openSpace($0) })
            )
        case .explore(let route):
            if let explore {
                CreatorExploreDestination(route: route)
                    .environment(explore)
                    .modifier(CreatorExploreFeedback(explore: explore))
            }
        case .report(let target):
            ReportView(
                target: target,
                onBack: { popRoute() },
                onMyReports: {
                    popRoute()
                    path.append(.myReports)
                }
            )
        case .myReports:
            MyReportsView(
                onBack: { popRoute() },
                onOpenDetail: { id in path.append(.myReportDetail(id)) }
            )
        case .myReportDetail(let id):
            MyReportDetailView(
                reportId: id,
                onBack: { popRoute() }
            )
        }
    }

    private func openSpace(_ id: Int64) {
        openExplore(.spaceDetail(id))
    }

    private func openExplore(_ route: CreatorRoute) {
        guard let router = exploreRouter, let owner = router.session, owner.identity?.role == .creator else { return }
        if explore == nil {
            let chatPath = $path
            let explorePath: ExploreState.RouteStack = (get: {
                chatPath.wrappedValue.compactMap { route in
                    if case .explore(let exploreRoute) = route { return exploreRoute }
                    return nil
                }
            }, set: { routes in
                let chatRoutes = chatPath.wrappedValue.prefix { route in
                    if case .explore = route { return false }
                    return true
                }
                chatPath.wrappedValue = Array(chatRoutes) + routes.map(Route.explore)
            })
            explore = ExploreState(api: ExploreAPI(client: AppServices.apiClient, owner: owner), router: router, navigationPath: explorePath)
        }
        explore?.push(route)
    }

    private func popRoute() {
        if !path.isEmpty {
            path.removeLast()
        }
    }
}

private struct ConversationRow: View {
    let conversation: CommonConversation
    let onTap: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let unread = conversation.unread > 0
        Button(action: onTap) {
            HStack(spacing: 12) {
                thumbnailView
                VStack(alignment: .leading, spacing: 3) {
                    let titleLayout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                        : AnyLayout(HStackLayout(spacing: 8))
                    titleLayout {
                        Text(conversation.title)
                            .dsTypography(DsType.labelBold)
                            .foregroundStyle(DsColor.text)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(conversation.time)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                    }

                    HStack(spacing: 8) {
                        Text(conversation.lastMessage)
                            .dsTypography(unread ? DsType.captionStrong : DsType.caption)
                            .foregroundStyle(unread ? DsColor.text : DsColor.textSub)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if unread {
                            Text(CommonRoleLabels.unreadLabel(conversation.unread))
                                .dsTypography(DsType.captionBold)
                                .foregroundStyle(DsColor.onPoint)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 20, minHeight: 20)
                                .background(DsColor.point, in: Capsule())
                                .accessibilityLabel("안읽은 메시지 \(conversation.unread)개")
                        }
                    }

                    HStack(spacing: 6) {
                        if let counterpartRole = conversation.counterpartRole {
                            Text(CommonRoleLabels.shortRoleLabel(counterpartRole))
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(DsColor.toastSub)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(DsColor.surface, in: Capsule())
                        }
                        if !conversation.context.isEmpty {
                            Text(conversation.context)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                .lineLimit(1)
                        }
                    }
                }
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if let url = conversation.spaceThumbnailURL {
            DsImage(url: url, cornerRadius: 16)
                .frame(width: 52, height: 52)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0xE5E7EB), Color(hex: 0xC9CDD3)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Text("💬")
                    .font(.system(size: 20))
            }
            .frame(width: 52, height: 52)
            .accessibilityHidden(true)
        }
    }
}
