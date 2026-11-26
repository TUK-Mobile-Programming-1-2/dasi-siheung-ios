import SwiftUI

struct CreatorHomeView: View {
    var client: APIClient = .shared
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
                    switch route {
                    case .list: SpaceListView()
                    case .map: SpaceMapView()
                    case .spaceDetail(let id): ExploreSpaceDetail(id: id)
                    case .apply(let id): ApplyFlow(spaceID: id)
                    case .application(let id): CreatorApplicationDetail(id: id)
                    case .chat(let ref): ExploreChatRoom(reference: ref)
                    case .inbox: ExploreInbox()
                    }
                }
        }
        .overlay(alignment: .bottom) {
            if let toast = explore.toast {
                Text(toast).foregroundStyle(.white).padding().background(.black.opacity(0.85), in: Capsule())
                    .padding().allowsHitTesting(false).accessibilityAddTraits(.isStaticText)
            }
        }
        .task(id: explore.toastID) {
            guard explore.toast != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { explore.toast = nil }
        }
        .environment(explore)
    }
}

private enum HomeSheet: Int, Identifiable {
    case dates, people
    var id: Int { rawValue }
}

private struct DiscoveryHome: View {
    @Environment(ExploreState.self) private var state
    @State private var sheet: HomeSheet?
    @State private var region: ExploreRegion? = .baegot

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("어떤 공간을 찾고 있나요?").font(.title2.bold())
                    Button {
                        sheet = .dates
                    } label: {
                        Label(state.dates.homeLabel, systemImage: "calendar")
                    }
                    Button {
                        sheet = .people
                    } label: {
                        Label("동시 이용 \(state.people)명", systemImage: "person.2")
                    }
                    NavigationLink(value: CreatorRoute.list) {
                        Text("공간 검색").frame(maxWidth: .infinity)
                    }.buttonStyle(.borderedProminent)
                }.padding().background(DsColor.surface, in: RoundedRectangle(cornerRadius: 18))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
                    ForEach(ExploreActivity.allCases, id: \.self) { activity in
                        Button {
                            state.filter.activities = [activity]
                            state.push(.list)
                        } label: {
                            category(activity.label, activity.symbol)
                        }
                    }
                    NavigationLink(value: CreatorRoute.map) { category("지도", "map") }
                }
                Text("인기 공간").font(.title3.bold())
                RemoteExploreContent(load: {
                    try await state.api.send(Endpoints.spaces(sort: "POPULAR", size: 4)).content
                }) {
                    spaceRows(Array($0.prefix(4)))
                }
                Text("우리 동네 공간").font(.title3.bold())
                Picker("생활권", selection: $region) {
                    Text("전체").tag(nil as ExploreRegion?)
                    ForEach(ExploreRegion.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                }.pickerStyle(.segmented)
                RemoteExploreContent(load: {
                    try await state.api.send(Endpoints.spaces(region: region?.rawValue, size: 3)).content
                }) {
                    spaceRows(Array($0.prefix(3)))
                }.id(region)
            }.padding()
        }.navigationTitle("배곧동")
            .toolbar { NavigationLink(value: CreatorRoute.inbox) { Label("알림함", systemImage: "bell") } }
            .onAppear { state.refreshDates() }
            .sheet(item: $sheet) { item in
                switch item {
                case .dates:
                    ExploreCalendar(
                        period: state.dates, latest: ExploreDate.adding(90, to: ExploreDate.today),
                        select: state.setDates)
                case .people:
                    PeopleSheet(state.people, maxPeople: 50) {
                        state.people = $0
                        state.filter.people = $0
                    }
                }
            }
    }
    private func category(_ title: String, _ symbol: String) -> some View {
        VStack {
            Image(systemName: symbol).font(.title2).frame(width: 52, height: 52)
                .background(DsColor.pointTint, in: RoundedRectangle(cornerRadius: 15))
            Text(title).font(.caption.bold()).foregroundStyle(DsColor.text)
        }.frame(maxWidth: .infinity)
    }
    @ViewBuilder private func spaceRows(_ spaces: [SpaceSummaryDTO]) -> some View {
        if spaces.isEmpty { Text("아직 등록된 공간이 없어요").foregroundStyle(.secondary) }
        ForEach(spaces, id: \.id) { space in
            NavigationLink(value: CreatorRoute.spaceDetail(space.id)) { SpaceRow(space: space) }.buttonStyle(.plain)
        }
    }
}
