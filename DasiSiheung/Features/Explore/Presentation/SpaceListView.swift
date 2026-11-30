import SwiftUI

private enum SearchSheet: String, Identifiable {
    case filter, sort, dates, people
    var id: Self { self }
}

struct SpaceListView: View {
    @Environment(ExploreState.self) private var state
    @State private var results = ExploreResults()
    @State private var text = ""
    @FocusState private var searching: Bool
    @State private var sheet: SearchSheet?
    @State private var loadedFilter: ExploreFilter?
    @State private var favoritesLoaded = false

    private var searchControls: some View {
        VStack(spacing: 12) {
            HStack(spacing: DsSpace.sm) {
                HStack(spacing: DsSpace.sm) {
                    DsIcon(.search, size: 20, color: DsColor.text)
                    TextField(
                        "",
                        text: $text.limited(50),
                        prompt: Text("공간명, 활동 목적 검색").foregroundColor(DsColor.textSub)
                    )
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.text)
                    .tint(DsColor.point)
                    .focused($searching)
                    .submitLabel(.search)
                    .onSubmit {
                        state.search(text)
                        searching = false
                    }
                    .accessibilityLabel("공간 검색")

                    if !text.isEmpty {
                        Button {
                            text = ""
                        } label: {
                            DsIcon(.close, size: 16, color: DsColor.textSub)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("검색어 지우기")
                    }

                    Button("검색") {
                        state.search(text)
                        searching = false
                    }
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                }
                .padding(.horizontal, DsSpace.gutter)
                .frame(minHeight: 48)
                .background(DsColor.surface, in: Capsule())

                ExploreRoundIconButton(icon: .map, label: "지도로 보기") {
                    state.push(.map)
                }
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 4)

            ExploreDatePeopleBar(
                period: state.filter.period,
                people: state.filter.people,
                onTapDate: {
                    searching = false
                    sheet = .dates
                },
                onClearDate: { state.clearDates() },
                onTapPeople: {
                    searching = false
                    sheet = .people
                },
                onClearPeople: { state.clearPeople() }
            )
            .padding(.horizontal, DsSpace.gutter)

            if !state.recent.isEmpty {
                HStack(spacing: DsSpace.sm) {
                    Text("최근 검색")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(state.recent, id: \.self) { term in
                                HStack(spacing: 2) {
                                    Button(term) {
                                        text = term
                                        state.search(term)
                                        searching = false
                                    }
                                    .dsTypography(DsType.labelBold)
                                    .foregroundStyle(DsColor.text)
                                    Button {
                                        state.forget(term)
                                    } label: {
                                        DsIcon(.close, size: 14, color: DsColor.textSub)
                                            .frame(width: 28, height: 28)
                                    }
                                    .accessibilityLabel("\(term) 지우기")
                                }
                                .padding(.leading, 8)
                                .padding(.trailing, 2)
                                .frame(minHeight: 36)
                            }
                        }
                    }
                    Button("전체 삭제") {
                        state.clearRecentSearches()
                    }
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                    .frame(minHeight: 36)
                }
                .padding(.horizontal, DsSpace.gutter)
            }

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
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                searchControls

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
                            message: "필터를 줄이거나 다른 지역을 골라 보세요."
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
        .background(DsColor.bg)
        .navigationTitle("공간 탐색").navigationBarTitleDisplayMode(.large)
        .toolbar {
            NavigationLink(value: CreatorRoute.inbox) {
                Label("알림", systemImage: "bell")
            }
        }
        .onAppear {
            state.refreshDates()
            text = state.filter.keyword
        }
        .task(id: state.filter) {
            guard loadedFilter != state.filter || results.items.isEmpty else { return }
            loadedFilter = state.filter
            results.reset()
            await next()
        }
        .task {
            do {
                let items = try await state.api.all(id: \SpaceSummaryDTO.id) {
                    Endpoints.myFavorites(page: $0, size: $1)
                }
                try Task.checkCancellation()
                state.replaceFavorites(Set(items.map(\.id)))
                favoritesLoaded = true
            } catch {
                // Non-fatal: keep favorite controls usable even if preload fails.
            }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .dates:
                ExploreCalendar(
                    period: state.filter.period,
                    latest: ExploreDate.adding(90, to: ExploreDate.today),
                    onClear: { state.clearDates() },
                    select: { state.setDates($0) }
                )
            case .people:
                PeopleSheet(
                    state.filter.people ?? state.people,
                    maxPeople: 50,
                    onClear: state.filter.people != nil ? { state.clearPeople() } : nil,
                    select: state.setPeople
                )
            case .filter: ExploreFilterSheet(initial: state.filter)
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
    private func next() async {
        let filter = state.filter
        await results.next(filter: filter) { try await state.api.search(filter, page: $0, size: 20) }
    }
}

extension Set {
    mutating func toggle(_ value: Element) {
        if !insert(value).inserted { remove(value) }
    }
}

struct ExploreFilterSheet: View {
    @Environment(ExploreState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var draft: ExploreFilter
    @State private var count: Int?
    @State private var countError = false
    @State private var dates = false
    @State private var minPriceText = ""
    @State private var maxPriceText = ""
    var onApplied: (() -> Void)? = nil

    private struct BudgetPreset: Identifiable {
        let label: String
        let maxPrice: Int?
        var id: String { label }
    }

    private let budgetPresets: [BudgetPreset] = [
        BudgetPreset(label: "3만원 이하", maxPrice: 30_000),
        BudgetPreset(label: "5만원 이하", maxPrice: 50_000),
        BudgetPreset(label: "협의 가능", maxPrice: nil),
    ]

    private let facilityOrder = [
        "WIFI", "ELECTRICITY", "WATER", "RESTROOM", "AIR_CONDITIONER",
        "HEATING", "PARKING", "TABLE_CHAIR", "DISPLAY_SHELF", "SINK", "SIGNBOARD",
    ]

    init(initial: ExploreFilter, onApplied: (() -> Void)? = nil) {
        _draft = State(initialValue: initial)
        _minPriceText = State(initialValue: initial.minPrice > 0 ? String(initial.minPrice) : "")
        _maxPriceText = State(initialValue: (initial.maxPrice ?? 0) > 0 ? String(initial.maxPrice!) : "")
        self.onApplied = onApplied
    }

    private var minPriceBinding: Binding<String> {
        Binding(
            get: { minPriceText },
            set: { newValue in
                minPriceText = String(newValue.filter { $0.isASCII && $0.isNumber }.prefix(7))
                updatePrices()
            }
        )
    }

    private var maxPriceBinding: Binding<String> {
        Binding(
            get: { maxPriceText },
            set: { newValue in
                maxPriceText = String(newValue.filter { $0.isASCII && $0.isNumber }.prefix(7))
                updatePrices()
            }
        )
    }

    private func updatePrices() {
        let rawMin = max(0, Int(minPriceText) ?? 0)
        draft.minPrice = rawMin
        if let rawMax = Int(maxPriceText), rawMax > 0 {
            draft.maxPrice = max(rawMin, rawMax)
        } else {
            draft.maxPrice = nil
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    filterGroup("지역", hint: "여러 개 선택") {
                        ForEach(ExploreRegion.allCases, id: \.self) { region in
                            DsChip(region.label, selected: draft.regions.contains(region)) {
                                draft.regions.toggle(region)
                            }
                        }
                    }

                    filterGroup("활동 목적") {
                        ForEach(ExploreActivity.allCases, id: \.self) { activity in
                            DsChip(activity.label, selected: draft.activities.contains(activity)) {
                                draft.activities.toggle(activity)
                            }
                        }
                    }

                    filterGroup("예산", hint: "1일 기준") {
                        ForEach(budgetPresets) { preset in
                            let selected = preset.maxPrice == nil
                                ? draft.negotiable
                                : (draft.minPrice == 0 && draft.maxPrice == preset.maxPrice)
                            DsChip(preset.label, selected: selected) {
                                if let limit = preset.maxPrice {
                                    if selected {
                                        draft.maxPrice = nil
                                    } else {
                                        draft.minPrice = 0
                                        draft.maxPrice = limit
                                    }
                                    syncPriceFieldsFromDraft()
                                } else {
                                    draft.negotiable.toggle()
                                }
                            }
                        }
                    }

                    HStack(alignment: .top, spacing: 8) {
                        DsInputField(
                            text: minPriceBinding,
                            label: "최소 금액",
                            placeholder: "0원",
                            helper: draft.minPrice > 0 ? DsWonFormatter.format(String(draft.minPrice)) : "0원",
                            keyboardType: .numberPad
                        )
                        DsInputField(
                            text: maxPriceBinding,
                            label: "최대 금액",
                            placeholder: "상한 없음",
                            helper: (draft.maxPrice ?? 0) > 0
                                ? DsWonFormatter.format(String(draft.maxPrice!))
                                : "상한 없음",
                            keyboardType: .numberPad
                        )
                    }
                    .padding(.top, 12)

                    HStack(spacing: 12) {
                        Text("금액 협의 가능만 보기")
                            .dsTypography(DsType.bodyStrong)
                            .foregroundStyle(DsColor.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        DsSwitch(isOn: $draft.negotiable)
                    }
                    .frame(minHeight: 48)
                    .padding(.top, 12)

                    filterGroup("시설") {
                        ForEach(facilityOrder, id: \.self) { code in
                            DsChip(ExploreFormat.facilities[code] ?? code, selected: draft.facilities.contains(code)) {
                                draft.facilities.toggle(code)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("이용 조건")
                            .dsTypography(DsType.heading)
                            .foregroundStyle(DsColor.text)

                        HStack(spacing: 8) {
                            let dateShape = RoundedRectangle(cornerRadius: DsRadius.sm)
                            Button {
                                dates = true
                            } label: {
                                HStack(spacing: DsSpace.sm) {
                                    DsIcon(.calendar, size: 18, color: DsColor.textSub)
                                    Text(draft.period?.short ?? "기간 선택")
                                        .dsTypography(DsType.body)
                                        .foregroundStyle(draft.period != nil ? DsColor.text : DsColor.textSub)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, DsSpace.gutter)
                                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                                .background(DsColor.surfaceRaised, in: dateShape)
                                .overlay {
                                    dateShape.strokeBorder(DsColor.lineStrong, lineWidth: 1)
                                }
                            }
                            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))

                            if draft.period != nil {
                                DsCompactButton("해제", style: .secondary) {
                                    draft.period = nil
                                }
                            }
                        }

                        HStack(spacing: 12) {
                            Text("인원 조건")
                                .dsTypography(DsType.bodyStrong)
                                .foregroundStyle(DsColor.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            DsSwitch(isOn: Binding(
                                get: { draft.people != nil },
                                set: { draft.people = $0 ? state.people : nil }
                            ))
                        }
                        .frame(minHeight: 48)

                        if draft.people != nil {
                            ExplorePeopleStepper(
                                value: Binding(get: { draft.people ?? 1 }, set: { draft.people = $0 }),
                                max: 50
                            )
                        }
                    }
                    .padding(.top, 20)

                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, DsSpace.gutter)
            }
            .background(DsColor.bg.ignoresSafeArea())
            .dsScrollEdgeEffect(.all)
            .navigationTitle("필터")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: DsSpace.sm) {
                    DsDivider()
                    VStack(spacing: DsSpace.sm) {
                        if countError {
                            Text("공간 수를 불러오지 못했어요")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                        let actionLayout = dynamicTypeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(spacing: 8))
                            : AnyLayout(HStackLayout(spacing: 8))
                        actionLayout {
                            DsButton("초기화", style: .secondary) {
                                draft.reset()
                                syncPriceFieldsFromDraft()
                            }
                            .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : 104)

                            DsButton(count.map { "공간 \($0)곳 보기" } ?? "공간 보기") {
                                state.filter = draft
                                if let period = draft.period { state.dates = period }
                                if let people = draft.people { state.people = people }
                                dismiss()
                                onApplied?()
                            }
                        }
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                }
                .background(DsColor.bg)
            }
            .sheet(isPresented: $dates) {
                ExploreCalendar(period: draft.period, latest: ExploreDate.adding(90, to: ExploreDate.today)) {
                    draft.period = $0
                }
            }
            .task(id: draft) {
                count = nil
                countError = false
                let filter = draft
                do {
                    try await Task.sleep(for: .milliseconds(200))
                    let page = try await state.api.search(filter, page: 0, size: 100)
                    try Task.checkCancellation()
                    count = page.total
                    if page.total == nil {
                        var ids = Set(page.items.map(\.id))
                        var more = page.hasNext
                        var index = 1
                        while more && index < 200 {
                            let next = try await state.api.search(filter, page: index, size: 100)
                            try Task.checkCancellation()
                            ids.formUnion(next.items.map(\.id))
                            more = next.hasNext
                            index += 1
                        }
                        count = more ? nil : ids.count
                    }
                } catch { if !Task.isCancelled { countError = true } }
            }
        }
        .tint(DsColor.text)
    }

    private func filterGroup<Content: View>(
        _ title: String,
        hint: String? = nil,
        @ViewBuilder chips: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                if let hint {
                    Text(hint)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            }
            DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                chips()
            }
        }
        .padding(.top, 20)
    }

    private func syncPriceFieldsFromDraft() {
        minPriceText = draft.minPrice > 0 ? String(draft.minPrice) : ""
        maxPriceText = (draft.maxPrice ?? 0) > 0 ? String(draft.maxPrice!) : ""
    }
}
