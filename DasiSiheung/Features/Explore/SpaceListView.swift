import SwiftUI

private enum SearchSheet: String, Identifiable {
    case filter, sort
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

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                TextField("지역·공간명 검색", text: $text.limited(50)).focused($searching)
                    .submitLabel(.search).onSubmit {
                        state.search(text)
                        searching = false
                    }
                Button("검색") {
                    state.search(text)
                    searching = false
                }
            }.padding(10).background(DsColor.surface, in: Capsule()).padding(.horizontal)
            if searching && !state.recent.isEmpty {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(state.recent, id: \.self) { term in
                            Button(term) {
                                text = term
                                state.search(term)
                                searching = false
                            }
                            Button {
                                state.forget(term)
                            } label: {
                                Image(systemName: "xmark")
                            }.accessibilityLabel("\(term) 삭제")
                        }
                    }.padding(.horizontal)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    Button("필터") { sheet = .filter }
                    Button(state.filter.sort.label) { sheet = .sort }
                    chip("주차 가능", active: state.filter.facilities.contains("PARKING")) {
                        state.filter.facilities.toggle("PARKING")
                    }
                    chip("금액 협의", active: state.filter.negotiable) { state.filter.negotiable.toggle() }
                    if let period = state.filter.period {
                        chip(period.short, active: true) { state.filter.period = nil }
                    }
                    if let people = state.filter.people {
                        chip("\(people)명", active: true) { state.filter.people = nil }
                    }
                    ForEach(state.filter.regions.sorted { $0.label < $1.label }, id: \.self) { region in
                        chip(region.label, active: true) { state.filter.regions.remove(region) }
                    }
                    ForEach(state.filter.activities.sorted { $0.label < $1.label }, id: \.self) { activity in
                        chip(activity.label, active: true) { state.filter.activities.remove(activity) }
                    }
                    ForEach(state.filter.facilities.subtracting(["PARKING"]).sorted(), id: \.self) { code in
                        chip(ExploreFormat.facilities[code] ?? code, active: true) {
                            state.filter.facilities.remove(code)
                        }
                    }
                    if state.filter.minPrice > 0 || state.filter.maxPrice < 50_000 {
                        chip("요금 조건", active: true) {
                            state.filter.minPrice = 0
                            state.filter.maxPrice = 50_000
                        }
                    }
                }.buttonStyle(.bordered).padding(.horizontal)
            }
            List {
                if let total = results.total { Text("공간 \(total)곳").font(.caption).foregroundStyle(.secondary) }
                ForEach(results.items, id: \.id) { space in
                    HStack {
                        NavigationLink(value: CreatorRoute.spaceDetail(space.id)) { SpaceRow(space: space) }
                        Button {
                            Task { await state.toggleFavorite(space.id) }
                        } label: {
                            Image(systemName: state.favorites.contains(space.id) ? "heart.fill" : "heart")
                        }.buttonStyle(.borderless).disabled(!favoritesLoaded || state.favoriteBusy.contains(space.id))
                            .accessibilityLabel("찜 전환")
                    }.onAppear {
                        if results.items.suffix(3).contains(where: { $0.id == space.id }), results.error == nil {
                            Task { await next() }
                        }
                    }
                }
                if results.loading { ProgressView() }
                if let error = results.error {
                    Text(error)
                    Button("다시 시도") { Task { await next() } }
                } else if results.items.isEmpty && !results.loading {
                    Text("조건에 맞는 공간이 없어요")
                } else if results.hasNext && !results.loading {
                    Button("더 보기") { Task { await next() } }
                }
            }.listStyle(.plain)
        }
        .navigationTitle("공간 탐색").navigationBarTitleDisplayMode(.inline)
        .toolbar { NavigationLink(value: CreatorRoute.map) { Label("지도", systemImage: "map") } }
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
            } catch { if !Task.isCancelled { state.show(error.localizedDescription) } }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .filter: ExploreFilterSheet(initial: state.filter)
            case .sort:
                VStack(alignment: .leading) {
                    Text("정렬").font(.headline)
                    ForEach(ExploreSort.allCases, id: \.self) { sort in
                        Button(sort.label) {
                            state.filter.sort = sort
                            sheet = nil
                        }.padding(.vertical, 6)
                    }
                }.padding().presentationDetents([.height(290)])
            }
        }
    }
    private func chip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action).tint(active ? DsColor.pointText : .secondary)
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
    @State private var draft: ExploreFilter
    @State private var count: Int?
    @State private var countError = false
    @State private var dates = false
    init(initial: ExploreFilter) { _draft = State(initialValue: initial) }
    var body: some View {
        NavigationStack {
            Form {
                Section("생활권") {
                    ForEach(ExploreRegion.allCases, id: \.self) { region in
                        selection(region.label, draft.regions.contains(region)) { draft.regions.toggle(region) }
                    }
                }
                Section("활동 분류") {
                    ForEach(ExploreActivity.allCases, id: \.self) { activity in
                        selection(activity.label, draft.activities.contains(activity)) {
                            draft.activities.toggle(activity)
                        }
                    }
                }
                Section("시설") {
                    ForEach(ExploreFormat.facilities.keys.sorted(), id: \.self) { code in
                        selection(ExploreFormat.facilities[code]!, draft.facilities.contains(code)) {
                            draft.facilities.toggle(code)
                        }
                    }
                }
                Section("1일 요금") {
                    Stepper(
                        "최소 \(ExploreFormat.won(draft.minPrice))", value: $draft.minPrice, in: 0...draft.maxPrice,
                        step: 1000)
                    Stepper(
                        draft.maxPrice == 50_000 ? "상한 없음" : "최대 \(ExploreFormat.won(draft.maxPrice))",
                        value: $draft.maxPrice, in: draft.minPrice...50_000, step: 1000)
                    Toggle("금액 협의", isOn: $draft.negotiable)
                }
                Section("이용 조건") {
                    Button(draft.period?.short ?? "기간 선택") { dates = true }
                    if draft.period != nil { Button("기간 조건 해제") { draft.period = nil } }
                    Toggle(
                        "인원 조건",
                        isOn: Binding(get: { draft.people != nil }, set: { draft.people = $0 ? state.people : nil }))
                    if draft.people != nil {
                        Stepper(
                            "\(draft.people ?? 1)명",
                            value: Binding(get: { draft.people ?? 1 }, set: { draft.people = $0 }), in: 1...50)
                    }
                }
            }.navigationTitle("필터").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } }
                    ToolbarItem(placement: .primaryAction) { Button("초기화") { draft.reset() } }
                }
                .safeAreaInset(edge: .bottom) {
                    VStack {
                        if countError { Text("공간 수를 불러오지 못했어요").font(.caption) }
                        Button(count.map { "공간 \($0)곳 보기" } ?? "공간 보기") {
                            state.filter = draft
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                    }.padding(8)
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
    }
    private func selection(_ label: String, _ selected: Bool, _ toggle: @escaping () -> Void) -> some View {
        Button(action: toggle) {
            HStack {
                Text(label)
                Spacer()
                if selected { Image(systemName: "checkmark") }
            }
        }
        .foregroundStyle(DsColor.text).accessibilityAddTraits(selected ? .isSelected : [])
    }
}
