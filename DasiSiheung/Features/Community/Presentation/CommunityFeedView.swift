import SwiftUI

enum CommunityRoute: Hashable {
    case detail(String)
    case write(CommunityPostCategory?)
    case edit(String)
    case posted(String)
    case report(CommonReportTarget)
}

/// COMM-01 동네생활 피드 루트 화면.
struct CommunityFeedView: View {
    @State private var viewModel: FeedViewModel
    private let service: any CommunityServiceProtocol
    private let onNotifications: () -> Void

    @State private var path: [CommunityRoute] = []
    @State private var searching = false
    @State private var query = ""
    @State private var fabExpanded = true

    init(onNotifications: @escaping () -> Void = {}) {
        let live = LiveCommunityService()
        self.service = live
        self._viewModel = State(initialValue: FeedViewModel(service: live))
        self.onNotifications = onNotifications
    }

    init(service: any CommunityServiceProtocol, onNotifications: @escaping () -> Void = {}) {
        self.service = service
        self._viewModel = State(initialValue: FeedViewModel(service: service))
        self.onNotifications = onNotifications
    }

    var body: some View {
        NavigationStack(path: $path) {
            let isAll = viewModel.filter.category == nil

            VStack(spacing: 0) {
                if searching {
                    DsSearchBar(
                        text: $query,
                        placeholder: "제목·내용으로 글 검색",
                        onSearch: { viewModel.search(query) },
                        onClose: {
                            searching = false
                            query = ""
                            viewModel.search("")
                        }
                    )
                }

                if !searching && isAll && !viewModel.neighborhood.isEmpty {
                    Text(viewModel.neighborhood)
                        .dsTypography(DsType.label)
                        .foregroundStyle(DsColor.textSub)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, DsSpace.gutter)
                        .padding(.top, 4)
                        .padding(.bottom, 8)
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        topAnchorTracker
                        categoryChipsRow(isAll: isAll)

                        if isAll {
                            CommunityInfoNote(
                                text: "결제·배송 없이 앱 밖에서 직접 협의해요. 불법·위험 물품은 올릴 수 없어요."
                            )
                            .padding(.horizontal, DsSpace.gutter)
                            .padding(.bottom, 4)
                        }

                        feedStateContent(isAll: isAll)
                    }
                    .padding(.bottom, 24)
                }
                .coordinateSpace(name: "communityFeedScroll")
                .dsScrollEdgeEffect(.all)
                .safeAreaInset(edge: .bottom, alignment: .trailing) {
                    CommunityWriteFAB(
                        style: isAll ? .dark : .point,
                        expanded: fabExpanded
                    ) {
                        path.append(.write(viewModel.filter.category))
                    }
                    .padding(.trailing, DsSpace.gutter)
                    .padding(.bottom, 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(DsColor.bg.ignoresSafeArea())
            .navigationTitle("동네생활")
            .navigationBarTitleDisplayMode(isAll ? .large : .inline)
            .toolbar(searching ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                if !searching {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            searching = true
                        } label: {
                            Label("검색", systemImage: "magnifyingglass")
                        }
                        Button(action: onNotifications) {
                            Label("알림", systemImage: "bell")
                        }
                    }
                }
            }
            .dsToolbarMinimizeOnScroll()
            .navigationDestination(for: CommunityRoute.self) { route in
                destinationView(for: route)
            }
        }
        .onChange(of: query) { _, newValue in
            if newValue.count > 50 {
                query = String(newValue.prefix(50))
            }
        }
    }

    private var topAnchorTracker: some View {
        GeometryReader { proxy in
            let minY = proxy.frame(in: .named("communityFeedScroll")).minY
            Color.clear
                .onChange(of: minY) { _, newY in
                    let shouldExpand = newY >= -8
                    if fabExpanded != shouldExpand {
                        fabExpanded = shouldExpand
                    }
                }
        }
        .frame(height: 0)
    }

    private func categoryChipsRow(isAll: Bool) -> some View {
        let categories: [CommunityPostCategory?] = [nil] + CommunityPostCategory.allCases
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(categories, id: \.self) { category in
                    let isSelected = viewModel.filter.category == category
                    let label = category?.label ?? "전체"
                    if isAll {
                        Button {
                            viewModel.selectCategory(category)
                        } label: {
                            Text(label)
                                .dsTypography(isSelected ? DsType.captionBold : DsType.captionStrong)
                                .foregroundStyle(isSelected ? DsColor.bg : DsColor.text)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .frame(minHeight: 38)
                                .background(
                                    isSelected ? DsColor.text : DsColor.surfaceRaised,
                                    in: Capsule()
                                )
                                .overlay {
                                    if !isSelected {
                                        Capsule().strokeBorder(DsColor.line, lineWidth: 1)
                                    }
                                }
                        }
                        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    } else {
                        DsChip(label, selected: isSelected) {
                            viewModel.selectCategory(category)
                        }
                    }
                }
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, isAll ? 0 : 4)
            .padding(.bottom, isAll ? 12 : 8)
        }
    }

    @ViewBuilder
    private func feedStateContent(isAll: Bool) -> some View {
        switch viewModel.first {
        case .pending:
            Color.clear.frame(height: 1)
        case .skeleton:
            VStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { _ in
                    skeletonPostRow
                }
            }
            .padding(.horizontal, DsSpace.gutter)
        case .failed:
            DsErrorState(
                message: "네트워크 상태를 확인한 뒤 다시 시도해 주세요.",
                title: "게시글을 불러오지 못했어요",
                onRetry: { viewModel.reload() }
            )
            .padding(.horizontal, DsSpace.gutter)
            .containerRelativeFrame(.vertical, alignment: .center) { height, _ in
                max(300, height - (isAll ? 140 : 72))
            }
        case .loaded:
            if viewModel.items.isEmpty && !viewModel.filter.keyword.isEmpty {
                DsStatusBody(
                    icon: .search,
                    tint: DsColor.point,
                    background: DsColor.pointTint,
                    title: "'\(viewModel.filter.keyword)' 검색 결과가 없어요",
                    message: "다른 검색어로 찾아보거나\n분류를 '전체'로 바꿔 보세요."
                )
                .padding(.horizontal, DsSpace.gutter)
                .containerRelativeFrame(.vertical, alignment: .center) { height, _ in
                    max(300, height - (isAll ? 140 : 72))
                }
            } else if viewModel.items.isEmpty {
                let copy = emptyCopy(for: viewModel.filter.category)
                DsStatusBody(
                    icon: .navCommunity,
                    tint: DsColor.point,
                    background: DsColor.pointTint,
                    title: copy.title,
                    message: copy.message
                ) {
                    DsButton("첫 글 쓰기", style: .secondary) {
                        path.append(.write(viewModel.filter.category))
                    }
                    .frame(width: 200)
                }
                .padding(.horizontal, DsSpace.gutter)
                .containerRelativeFrame(.vertical, alignment: .center) { height, _ in
                    max(300, height - (isAll ? 140 : 72))
                }
            } else {
                ForEach(Array(viewModel.items.enumerated()), id: \.element.id) { index, post in
                    VStack(spacing: 0) {
                        if isAll {
                            mainPostRow(post)
                            if index < viewModel.items.count - 1 || viewModel.hasMore {
                                DsDivider()
                            }
                        } else {
                            categoryPostRow(post)
                            DsDivider()
                        }
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .onAppear {
                        if index >= viewModel.items.count - 3 && !viewModel.moreFailed {
                            viewModel.loadMore()
                        }
                    }
                }

                if viewModel.loadingMore {
                    Text("다음 게시글을 불러오는 중…")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                        .padding(.bottom, 24)
                }

                if viewModel.moreFailed {
                    VStack(spacing: 8) {
                        Text("다음 게시글을 불러오지 못했어요")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                        DsButton("다시 시도", style: .secondary) {
                            viewModel.loadMore()
                        }
                        .frame(width: 160)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private func mainPostRow(_ post: CommunityPost) -> some View {
        Button {
            path.append(.detail(post.id))
        } label: {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        CommunityPostTag(post.category.label)
                        if let regionLabel = post.regionLabel {
                            Text(regionLabel)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                    }

                    Text(post.title)
                        .dsTypography(DsType.bodyBold)
                        .foregroundStyle(DsColor.text)
                        .lineLimit(1)
                        .multilineTextAlignment(.leading)

                    if !post.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(post.summary)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                            .lineLimit(1)
                            .multilineTextAlignment(.leading)
                    }

                    HStack(spacing: 6) {
                        Text(post.author)
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.textSub)
                        Text("·")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                        Text(post.postedAgo)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)

                        HStack(spacing: 4) {
                            DsIcon(.chat, size: 13, color: DsColor.textSub)
                            Text("\(post.commentCount)")
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(DsColor.textSub)
                        }
                        .padding(.leading, 4)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("댓글 \(post.commentCount)개")
                    }
                    .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let thumbnailURL = post.thumbnailURL {
                    DsImage(url: thumbnailURL, cornerRadius: 12)
                        .frame(width: 84, height: 84)
                }
            }
            .padding(.vertical, 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
    }

    private func categoryPostRow(_ post: CommunityPost) -> some View {
        Button {
            path.append(.detail(post.id))
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    if let regionLabel = post.regionLabel {
                        CommunityPostTag(regionLabel)
                    }
                    CommunityPostTag(post.subLabel)
                }

                Text(post.title)
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if !post.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(post.summary)
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                HStack(spacing: 8) {
                    Text(post.author)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                    Text("댓글 \(post.commentCount)")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                    Text(post.postedAgo)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
    }

    private var skeletonPostRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            DsSkeleton(.box)
                .frame(width: 96, height: 20)
            DsSkeleton(.line)
                .frame(height: 18)
                .padding(.trailing, 48)
            DsSkeleton(.line)
                .frame(height: 14)
                .padding(.trailing, 112)
            DsSkeleton(.line)
                .frame(width: 120, height: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }

    private func emptyCopy(for category: CommunityPostCategory?) -> (title: String, message: String) {
        switch category {
        case .SPACE_STORY:
            return ("아직 공간 활용 이야기가 없어요", "빈 상가를 어떻게 쓰고 있는지\n첫 이야기를 남겨 보세요.")
        case nil:
            return ("아직 동네생활 글이 없어요", "동네 창작자·제공자와 나누고 싶은 소식을\n처음으로 남겨 보세요.")
        case .some(let cat):
            return ("아직 \(cat.label) 글이 없어요", "동네 창작자·제공자와 나누고 싶은 소식을\n처음으로 남겨 보세요.")
        }
    }

    @ViewBuilder
    private func destinationView(for route: CommunityRoute) -> some View {
        switch route {
        case .detail(let postId):
            PostDetailView(
                postId: postId,
                service: service,
                onBack: {
                    if !path.isEmpty { path.removeLast() }
                },
                onEdit: { id in
                    path.append(.edit(id))
                },
                onDeleted: {
                    if !path.isEmpty { path.removeLast() }
                },
                onReport: { target in
                    path.append(.report(target))
                }
            )
        case .write(let startCategory):
            PostWriteView(
                startCategory: startCategory,
                service: service,
                onBack: {
                    if !path.isEmpty { path.removeLast() }
                },
                onPosted: { postId in
                    if !path.isEmpty { path.removeLast() }
                    path.append(.posted(postId))
                },
                onViewSavedPost: { postId in
                    if !path.isEmpty { path.removeLast() }
                    path.append(.detail(postId))
                }
            )
        case .edit(let editId):
            PostWriteView(
                editingId: editId,
                service: service,
                onBack: {
                    if !path.isEmpty { path.removeLast() }
                },
                onPosted: { _ in
                    if !path.isEmpty { path.removeLast() }
                },
                onViewSavedPost: { _ in
                    if !path.isEmpty { path.removeLast() }
                }
            )
        case .posted(let postId):
            PostPostedView(
                onViewPost: {
                    if !path.isEmpty { path.removeLast() }
                    path.append(.detail(postId))
                },
                onFeed: {
                    path.removeAll()
                }
            )
        case .report(let target):
            ReportView(target: target) {
                if !path.isEmpty { path.removeLast() }
            }
        }
    }
}
