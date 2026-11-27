import SwiftUI

private enum SearchViewSheet: String, Identifiable {
    case dates, people, filter, sort
    var id: Self { self }
}

struct ExploreSearchView: View {
    @Environment(ExploreState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @State private var text = ""
    @State private var draftPeriod: RentalPeriod?
    @State private var draftPeople: Int?
    @State private var draftActivities: Set<ExploreActivity> = []
    @State private var draftRegions: Set<ExploreRegion> = []
    @State private var showingResults = false
    @State private var hasSubmitted = false
    @State private var resetDetailedFilters = false
    @FocusState private var searchFocused: Bool
    @State private var sheet: SearchViewSheet?
    @State private var results = ExploreResults()
    @State private var loadedFilter: ExploreFilter?
    @State private var initialized = false

    private var activePeriod: RentalPeriod? {
        showingResults ? state.filter.period : draftPeriod
    }

    private var activePeople: Int? {
        showingResults ? state.filter.people : draftPeople
    }

    private var hasDetailedFilters: Bool {
        !resetDetailedFilters && (
            !state.filter.facilities.isEmpty
                || state.filter.negotiable
                || state.filter.minPrice > 0
                || (state.filter.maxPrice ?? 0) > 0
        )
    }

    private var hasDraftConditions: Bool {
        !text.trimmed.isEmpty
            || draftPeriod != nil
            || draftPeople != nil
            || !draftActivities.isEmpty
            || !draftRegions.isEmpty
            || hasDetailedFilters
    }

    var body: some View {
        VStack(spacing: 0) {
            topSearchBar

            ExploreDatePeopleBar(
                period: activePeriod,
                people: activePeople,
                onTapDate: {
                    searchFocused = false
                    sheet = .dates
                },
                onClearDate: {
                    draftPeriod = nil
                    if showingResults { state.clearDates() }
                },
                onTapPeople: {
                    searchFocused = false
                    sheet = .people
                },
                onClearPeople: {
                    draftPeople = nil
                    if showingResults { state.clearPeople() }
                }
            )
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 4)
            .padding(.bottom, 10)

            if showingResults {
                resultsBody
            } else {
                searchEntryBody
            }
        }
        .background(DsColor.bg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .onChange(of: searchFocused) { _, focused in
            if focused && showingResults {
                showingResults = false
            }
        }
        .onChange(of: state.filter) { _, newFilter in
            if showingResults {
                syncDrafts(from: newFilter)
            }
        }
        .onAppear {
            state.refreshDates()
            if !initialized {
                initialized = true
                syncDrafts(from: state.filter)
                showingResults = false
                searchFocused = true
            } else {
                syncDrafts(from: state.filter)
            }
        }
        .task(id: showingResults ? state.filter : nil) {
            guard showingResults else { return }
            guard loadedFilter != state.filter || results.items.isEmpty else { return }
            loadedFilter = state.filter
            results.reset()
            await next()
        }
        .task {
            guard state.favorites.isEmpty else { return }
            do {
                let items = try await state.api.all(id: \SpaceSummaryDTO.id) {
                    Endpoints.myFavorites(page: $0, size: $1)
                }
                try Task.checkCancellation()
                state.replaceFavorites(Set(items.map(\.id)))
            } catch {
                // Non-fatal: keep favorite controls usable even if preload fails.
            }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .dates:
                ExploreCalendar(
                    period: activePeriod,
                    latest: ExploreDate.adding(90, to: ExploreDate.today),
                    onClear: {
                        draftPeriod = nil
                        if showingResults { state.clearDates() }
                    }
                ) { selected in
                    draftPeriod = selected
                    if showingResults { state.setDates(selected) }
                }
            case .people:
                PeopleSheet(
                    activePeople ?? state.people,
                    maxPeople: 50,
                    onClear: activePeople != nil ? {
                        draftPeople = nil
                        if showingResults { state.clearPeople() }
                    } : nil
                ) { selected in
                    draftPeople = selected
                    if showingResults { state.setPeople(selected) }
                }
            case .filter:
                ExploreFilterSheet(initial: state.filter)
            case .sort:
                DsBottomSheet(title: "정렬") {
                    VStack(spacing: 4) {
                        ForEach(ExploreSort.allCases, id: \.self) { sort in
                            DsSheetOption(sort.label, selected: state.filter.sort == sort) {
                                state.filter.sort = sort
                                sheet = nil
                            }
                        }
                    }
                }
                .tint(DsColor.text)
            }
        }
    }

    private var topSearchBar: some View {
        HStack(spacing: DsSpace.sm) {
            DsIconButton(.back, accessibilityLabel: "뒤로") {
                if !showingResults && hasSubmitted {
                    searchFocused = false
                    syncDrafts(from: state.filter)
                    showingResults = true
                } else {
                    dismiss()
                }
            }

            HStack(spacing: DsSpace.sm) {
                DsIcon(.search, size: 18, color: DsColor.textSub)
                TextField(
                    "",
                    text: $text.limited(50),
                    prompt: Text("어떤 공간을 찾고 있나요?").foregroundColor(DsColor.textSub)
                )
                .dsTypography(DsType.label)
                .foregroundStyle(DsColor.text)
                .tint(DsColor.point)
                .focused($searchFocused)
                .submitLabel(.search)
                .onSubmit { submitSearch() }
                .accessibilityLabel("공간 검색")

                if !text.isEmpty {
                    Button {
                        text = ""
                        showingResults = false
                        searchFocused = true
                    } label: {
                        DsIcon(.close, size: 16, color: DsColor.textSub)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("검색어 지우기")
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 10)
            .frame(height: 44)
            .background(DsColor.surface, in: Capsule())
            .contentShape(Capsule())
            .onTapGesture {
                searchFocused = true
            }

            if showingResults {
                ExploreRoundIconButton(icon: .map, label: "지도로 보기") {
                    state.push(.map)
                }
            }
        }
        .padding(.leading, 4)
        .padding(.trailing, DsSpace.gutter)
        .padding(.vertical, 6)
        .background(DsColor.bg.ignoresSafeArea(edges: .top))
    }

    private var searchEntryBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !state.recent.isEmpty {
                    recentSearchesSection
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("활동 목적")
                        .dsTypography(DsType.heading)
                        .foregroundStyle(DsColor.text)
                    DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(ExploreActivity.allCases, id: \.self) { activity in
                            DsChip(activity.label, selected: draftActivities.contains(activity)) {
                                draftActivities.toggle(activity)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("지역")
                        .dsTypography(DsType.heading)
                        .foregroundStyle(DsColor.text)
                    DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        DsChip("시흥 전체", selected: draftRegions.isEmpty) {
                            draftRegions.removeAll()
                        }
                        ForEach(ExploreRegion.allCases, id: \.self) { region in
                            DsChip(region.label, selected: draftRegions.contains(region)) {
                                draftRegions.toggle(region)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            searchBottomBar
        }
    }

    private var recentSearchesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("최근 검색어")
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button("전체 삭제") {
                    state.clearRecentSearches()
                }
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
                .frame(minHeight: 36)
            }

            VStack(spacing: 0) {
                ForEach(state.recent, id: \.self) { term in
                    HStack(spacing: 10) {
                        Button {
                            text = term
                            submitSearch()
                        } label: {
                            HStack(spacing: 10) {
                                DsIcon(.search, size: 16, color: DsColor.textSub)
                                Text(term)
                                    .dsTypography(DsType.body)
                                    .foregroundStyle(DsColor.text)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            state.forget(term)
                        } label: {
                            DsIcon(.close, size: 14, color: DsColor.textSub)
                                .frame(width: 36, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(term) 지우기")
                    }

                    if term != state.recent.last {
                        DsDivider()
                    }
                }
            }
        }
    }

    private var searchBottomBar: some View {
        VStack(spacing: 0) {
            DsDivider()
            Group {
                if hasDraftConditions {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: 8))
                        : AnyLayout(HStackLayout(spacing: 8))
                    layout {
                        DsButton("초기화", style: .secondary) {
                            resetDrafts()
                        }
                        .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : 96)

                        DsPrimaryButton("공간 검색하기") {
                            submitSearch()
                        }
                    }
                } else {
                    DsPrimaryButton("공간 검색하기") {
                        submitSearch()
                    }
                }
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .background(DsColor.bg)
    }

    private var resultsBody: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                resultsHeader

                Group {
                    if results.loading && results.items.isEmpty {
                        ForEach(0..<3, id: \.self) { _ in
                            SkeletonSpaceCard()
                        }
                    } else if let error = results.error {
                        DsErrorState(
                            message: error,
                            title: "공간을 불러오지 못했어요",
                            onRetry: { Task { await next() } }
                        )
                    } else if results.items.isEmpty {
                        DsStatusBody(
                            icon: .search,
                            tint: DsColor.point,
                            background: DsColor.pointTint,
                            title: "조건에 맞는 공간이 없어요",
                            message: "필터를 줄이거나 다른 검색어를 입력해 보세요."
                        ) {
                            DsButton("필터 조정하기", style: .secondary) {
                                sheet = .filter
                            }
                            .frame(maxWidth: 200)
                        }
                    } else {
                        ForEach(results.items, id: \.id) { space in
                            SpaceListCard(
                                space: space,
                                isFavorite: state.favorites.contains(space.id),
                                favoriteDisabled: state.favoriteBusy.contains(space.id),
                                onFavorite: { Task { await state.toggleFavorite(space.id) } },
                                onTap: { state.push(.spaceDetail(space.id)) }
                            )
                            .onAppear {
                                if results.items.suffix(3).contains(where: { $0.id == space.id }), results.error == nil {
                                    Task { await next() }
                                }
                            }
                        }

                        if results.loading {
                            SkeletonSpaceCard()
                        } else if results.hasNext {
                            DsButton("더 보기", style: .secondary) {
                                Task { await next() }
                            }
                        }
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
            }
            .padding(.bottom, 12)
        }
        .dsScrollEdgeEffect(.all)
    }

    private var resultsHeader: some View {
        VStack(spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DsSpace.sm) {
                    DsChip("주차 가능", selected: state.filter.facilities.contains("PARKING")) {
                        state.filter.facilities.toggle("PARKING")
                    }
                    DsChip("금액 협의", selected: state.filter.negotiable) {
                        state.filter.negotiable.toggle()
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DsSpace.sm) {
                    ExploreFilterButton(count: state.filter.activeCount) {
                        sheet = .filter
                    }
                    ForEach(state.filter.activities.sorted { $0.label < $1.label }, id: \.self) { activity in
                        ExploreRemovableChip(label: activity.label) {
                            state.filter.activities.remove(activity)
                        }
                    }
                    ForEach(state.filter.regions.sorted { $0.label < $1.label }, id: \.self) { region in
                        ExploreRemovableChip(label: region.label) {
                            state.filter.regions.remove(region)
                        }
                    }
                    ForEach(state.filter.facilities.subtracting(["PARKING"]).sorted(), id: \.self) { code in
                        ExploreRemovableChip(label: ExploreFormat.facilities[code] ?? code) {
                            state.filter.facilities.remove(code)
                        }
                    }
                    if state.filter.minPrice > 0 || (state.filter.maxPrice ?? 0) > 0 {
                        ExploreRemovableChip(label: "요금 조건") {
                            state.filter.minPrice = 0
                            state.filter.maxPrice = nil
                        }
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
            }

            HStack {
                Text(
                    results.loading && results.items.isEmpty
                        ? "공간 찾는 중"
                        : results.total.map { "공간 \($0)곳" } ?? ""
                )
                .dsTypography(DsType.labelBold)
                .foregroundStyle(DsColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    sheet = .sort
                } label: {
                    HStack(spacing: 4) {
                        Text(state.filter.sort.label)
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.textSub)
                        DsIcon(.chevronDown, size: 16, color: DsColor.textSub)
                    }
                    .frame(minHeight: 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.field))
                .accessibilityLabel("정렬 바꾸기")
            }
            .padding(.horizontal, DsSpace.gutter)
        }
        .padding(.top, 4)
    }

    private func syncDrafts(from filter: ExploreFilter) {
        text = filter.keyword
        draftPeriod = filter.period
        draftPeople = filter.people
        draftActivities = filter.activities
        draftRegions = filter.regions
        resetDetailedFilters = false
    }

    private func resetDrafts() {
        text = ""
        draftPeriod = nil
        draftPeople = nil
        draftActivities.removeAll()
        draftRegions.removeAll()
        resetDetailedFilters = true
    }

    private func submitSearch() {
        searchFocused = false
        if resetDetailedFilters {
            state.filter.facilities.removeAll()
            state.filter.negotiable = false
            state.filter.minPrice = 0
            state.filter.maxPrice = nil
            resetDetailedFilters = false
        }
        state.search(text)
        if let draftPeriod {
            state.setDates(draftPeriod)
        } else {
            state.clearDates()
        }
        if let draftPeople {
            state.setPeople(draftPeople)
        } else {
            state.clearPeople()
        }
        state.filter.activities = draftActivities
        state.filter.regions = draftRegions
        hasSubmitted = true
        showingResults = true
    }

    private func next() async {
        let filter = state.filter
        await results.next(filter: filter) { try await state.api.search(filter, page: $0, size: 20) }
    }
}
