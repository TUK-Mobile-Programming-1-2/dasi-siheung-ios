import SwiftUI

struct CreatorHomeView: View {
    var client: APIClient = AppServices.apiClient
    @Environment(AppState.self) private var router
    var body: some View {
        if let owner = router.session, owner.identity?.role == .creator {
            CreatorExploreHost(router: router, owner: owner, client: client).id(owner.generation)
        }
    }
}

private struct CreatorExploreHost: View {
    @Bindable var router: AppState
    @State private var explore: ExploreState

    init(router: AppState, owner: SessionSnapshot, client: APIClient) {
        self.router = router
        _explore = State(initialValue: ExploreState(api: ExploreAPI(client: client, owner: owner), router: router))
    }

    var body: some View {
        NavigationStack(path: $router.homePath) {
            DiscoveryHome()
                .navigationDestination(for: CreatorRoute.self) { route in
                    CreatorExploreDestination(route: route)
                }
        }
        .modifier(CreatorExploreFeedback(explore: explore))
        .environment(explore)
        .onChange(of: router.pendingSimilarSeed?.id) { _, _ in
            applyPendingSimilarSeed()
        }
        .onAppear {
            applyPendingSimilarSeed()
        }
    }

    private func applyPendingSimilarSeed() {
        guard let seed = router.pendingSimilarSeed else { return }
        explore.refreshDates()
        let period = explore.filter.period.flatMap { $0.searchable() ? $0 : nil }
        explore.filter = ExploreFilter(
            regions: Set(seed.regions),
            activities: [seed.activity],
            period: period,
            people: explore.filter.people
        )
        router.pendingSimilarSeed = nil
    }
}

struct CreatorExploreDestination: View {
    let route: CreatorRoute
    @Environment(AppState.self) private var router
    @Environment(ExploreState.self) private var state
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch route {
        case .search:
            ExploreSearchView()
        case .list:
            SpaceListView()
        case .map:
            SpaceMapView()
        case .mapFocus(let id):
            SpaceMapView(focusSpaceID: id)
        case .spaceDetail(let id):
            ExploreSpaceDetail(id: id)
        case .spaceReviews(let id, let title):
            SpaceReviews(spaceID: id, spaceTitle: title.isEmpty ? nil : title)
        case .apply(let id):
            ApplyFlow(spaceID: id)
        case .application(let id):
            CreatorApplicationDetail(id: id)
        case .chat(let ref):
            ExploreChatRoom(reference: ref)
        case .inbox:
            ExploreInbox()
        case .writeReview(let applicationID):
            WriteReviewView(
                applicationId: applicationID,
                onBack: { dismiss() },
                onSpaceReviews: { spaceID in
                    if let id = Int64(spaceID) {
                        state.push(.spaceReviews(id, title: ""))
                    } else {
                        dismiss()
                    }
                },
                onApplications: {
                    router.homePath.removeAll()
                    router.creatorTab = .activity
                }
            )
        case .photoRecord(let applicationID, let spaceName, let period):
            PhotoRecordView(
                applicationId: applicationID,
                spaceName: spaceName,
                period: period,
                onBack: { dismiss() },
                onApplicationDetail: { dismiss() }
            )
        case .report(let target):
            ReportView(
                target: target,
                onBack: { dismiss() },
                onMyReports: {
                    dismiss()
                    state.push(.myReports)
                }
            )
        case .myReports:
            MyReportsView(
                onBack: { dismiss() },
                onOpenDetail: { id in state.push(.myReportDetail(id)) }
            )
        case .myReportDetail(let id):
            MyReportDetailView(
                reportId: id,
                onBack: { dismiss() }
            )
        }
    }
}

struct CreatorExploreFeedback: ViewModifier {
    let explore: ExploreState

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let toast = explore.toast {
                    DsToastView(message: toast, tone: explore.toastTone)
                        .padding(.horizontal, DsSpace.gutter)
                        .padding(.bottom, 16)
                        .allowsHitTesting(false)
                }
            }
            .task(id: explore.toastID) {
                guard explore.toast != nil else { return }
                try? await Task.sleep(for: .milliseconds(1500))
                if !Task.isCancelled { explore.toast = nil }
            }
    }
}

private enum HomeSheet: Int, Identifiable {
    case filter, region
    var id: Int { rawValue }
}

private struct HomeToolbarModifier<Leading: View, Trailing: View>: ViewModifier {
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    leading()
                }
                .sharedBackgroundVisibility(.hidden)

                ToolbarItemGroup(placement: .topBarTrailing) {
                    trailing()
                }
                .sharedBackgroundVisibility(.hidden)
            }
        } else {
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    leading()
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    trailing()
                }
            }
        }
    }
}

private struct DiscoveryHome: View {
    @Environment(ExploreState.self) private var state
    @State private var sheet: HomeSheet?
    @State private var region: ExploreRegion? = nil
    @State private var nearbySpaces: [SpaceSummaryDTO] = []
    @State private var nearbyLoading = true
    @State private var nearbyError: String?
    @State private var nearbyAttempt = 0

    private var regionHeaderLabel: String {
        region?.neighborhoodLabel ?? "시흥 전체"
    }

    private func selectRegion(_ next: ExploreRegion?) {
        if region != next {
            nearbySpaces = []
            nearbyLoading = true
            nearbyError = nil
        }
        region = next
        state.filter.regions = next.map { [$0] } ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                categoryGrid
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.top, 12)
                    .padding(.bottom, 6)

                ExploreSectionHead(
                    title: "인기 공간",
                    actionTitle: "전체보기"
                ) {
                    state.push(.list)
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 14)

                RemoteExploreContent(load: {
                    try await state.api.send(
                        Endpoints.spaces(
                            region: region?.rawValue,
                            sort: "POPULAR",
                            size: 4
                        )
                    ).content
                }, skeleton: {
                    HStack(spacing: DsSpace.md) {
                        ForEach(0..<2, id: \.self) { _ in
                            DsSkeleton(.box)
                                .frame(width: 156, height: 156)
                        }
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }) { spaces in
                    popularCards(Array(spaces.prefix(4)))
                }
                .id("popular-\(region?.rawValue ?? "ALL")")

                Spacer().frame(height: 28)

                Rectangle()
                    .fill(DsColor.surface)
                    .frame(maxWidth: .infinity)
                    .frame(height: 8)
                    .accessibilityHidden(true)

                ExploreSectionHead(
                    title: "우리 동네 공간",
                    actionTitle: "추천순",
                    actionIcon: "chevron.down"
                ) {
                    state.push(.list)
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 14)

                ExploreFilterButton(count: 0, label: "상세 필터") {
                    sheet = .filter
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.bottom, 18)

                nearbySection
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.bottom, 28)
            }
        }
        .background(DsColor.bg)
        .dsScrollEdgeEffect(.all)
        .navigationBarTitleDisplayMode(.inline)
        .dsToolbarMinimizeOnScroll()
        .modifier(HomeToolbarModifier(
            leading: {
                Button {
                    sheet = .region
                } label: {
                    HStack(spacing: 4) {
                        Text(regionHeaderLabel)
                            .dsTypography(DsType.title)
                            .foregroundStyle(DsColor.text)
                            .lineLimit(1)
                        DsIcon(.chevronDown, size: 16, color: DsColor.text)
                    }
                    .fixedSize()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("동네 선택, 현재 \(regionHeaderLabel)")
            },
            trailing: {
                Button {
                    state.push(.search)
                } label: {
                    Label("검색", systemImage: "magnifyingglass")
                }
                .accessibilityLabel("공간 검색")

                NavigationLink(value: CreatorRoute.inbox) {
                    Label("알림", systemImage: "bell")
                }
            }
        ))
        .onAppear { state.refreshDates() }
        .onChange(of: state.filter.regions) { _, nextRegions in
            let synced = nextRegions.count == 1 ? nextRegions.first : nil
            if region != synced {
                nearbySpaces = []
                nearbyLoading = true
                nearbyError = nil
                region = synced
            }
        }
        .task(id: "\(region?.rawValue ?? "ALL")-\(nearbyAttempt)") {
            nearbyLoading = nearbySpaces.isEmpty
            nearbyError = nil
            do {
                let items = try await state.api.send(Endpoints.spaces(region: region?.rawValue, size: 3)).content
                try Task.checkCancellation()
                nearbySpaces = Array(items.prefix(3))
                nearbyLoading = false
            } catch {
                if !Task.isCancelled {
                    nearbyLoading = false
                    if nearbySpaces.isEmpty {
                        nearbyError = error.localizedDescription
                    } else {
                        state.show(error.localizedDescription, tone: .error)
                    }
                }
            }
        }
        .task {
            do {
                let items = try await state.api.all(id: \SpaceSummaryDTO.id) {
                    Endpoints.myFavorites(page: $0, size: $1)
                }
                try Task.checkCancellation()
                state.replaceFavorites(Set(items.map(\.id)))
            } catch {
                // Non-fatal on Home so anonymous or transient failure does not block discovery.
            }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .filter:
                ExploreFilterSheet(initial: state.filter) {
                    state.push(.list)
                }
            case .region:
                DsBottomSheet(title: "동네 선택") {
                    VStack(spacing: 4) {
                        DsSheetOption("시흥 전체", selected: region == nil) {
                            selectRegion(nil)
                            sheet = nil
                        }
                        ForEach(ExploreRegion.allCases, id: \.self) { item in
                            DsSheetOption(item.neighborhoodLabel, selected: region == item) {
                                selectRegion(item)
                                sheet = nil
                            }
                        }
                    }
                }
            }
        }
    }

    private var categoryGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 16) {
            ForEach(ExploreActivity.allCases, id: \.self) { activity in
                let style = categoryAppearance(for: activity)
                Button {
                    state.filter.keyword = ""
                    state.filter.activities = [activity]
                    state.push(.list)
                } label: {
                    categoryTile(
                        title: activity.label,
                        icon: style.icon,
                        tint: style.tint,
                        background: style.background
                    )
                }
                .buttonStyle(.plain)
            }

            NavigationLink(value: CreatorRoute.map) {
                categoryTile(
                    title: "지도",
                    icon: .catMap,
                    tint: DsColor.Category.map,
                    background: DsColor.surface
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func categoryAppearance(
        for activity: ExploreActivity
    ) -> (icon: DsIconName, tint: Color, background: Color) {
        switch activity {
        case .popup: (.catPopup, DsColor.point, DsColor.pointTint)
        case .exhibit: (.catExhibit, DsColor.Category.exhibit, DsColor.surface)
        case .experience: (.catParty, DsColor.Category.party, DsColor.surface)
        case .workshop: (.catWorkshop, DsColor.Category.workshop, DsColor.surface)
        case .meetup: (.catMeetup, DsColor.Category.meetup, DsColor.surface)
        }
    }

    private func categoryTile(title: String, icon: DsIconName, tint: Color, background: Color) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(background)
                    .frame(width: 56, height: 56)
                DsIcon(icon, size: 26, color: tint)
            }
            Text(title)
                .dsTypography(DsType.captionStrong)
                .foregroundStyle(DsColor.text)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func popularCards(_ spaces: [SpaceSummaryDTO]) -> some View {
        if spaces.isEmpty {
            Text("선택한 조건에 맞는 공간이 없어요.")
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.textSub)
                .padding(.horizontal, DsSpace.gutter)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: DsSpace.md) {
                    ForEach(spaces, id: \.id) { space in
                        SpaceCardSmall(
                            space: space,
                            isFavorite: state.favorites.contains(space.id),
                            favoriteDisabled: state.favoriteBusy.contains(space.id),
                            onFavorite: { Task { await state.toggleFavorite(space.id) } },
                            onTap: { state.push(.spaceDetail(space.id)) }
                        )
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
            }
        }
    }

    @ViewBuilder
    private var nearbySection: some View {
        if nearbyLoading && nearbySpaces.isEmpty {
            VStack(spacing: 28) {
                ForEach(0..<2, id: \.self) { _ in
                    SkeletonSpaceCard()
                }
            }
        } else if let nearbyError, nearbySpaces.isEmpty {
            DsErrorState(message: nearbyError, onRetry: { nearbyAttempt += 1 })
        } else {
            nearbyCards(nearbySpaces)
        }
    }

    @ViewBuilder
    private func nearbyCards(_ spaces: [SpaceSummaryDTO]) -> some View {
        if spaces.isEmpty {
            Text("아직 등록된 공간이 없어요")
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.textSub)
        } else {
            VStack(spacing: 28) {
                ForEach(spaces, id: \.id) { space in
                    SpaceCardLarge(
                        space: space,
                        isFavorite: state.favorites.contains(space.id),
                        favoriteDisabled: state.favoriteBusy.contains(space.id),
                        onFavorite: { Task { await state.toggleFavorite(space.id) } },
                        onTap: { state.push(.spaceDetail(space.id)) }
                    )
                }
            }
        }
    }
}
