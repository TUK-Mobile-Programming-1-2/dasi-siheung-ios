import SwiftUI

struct RootView: View {
    @Bindable var appState: AppState
    @State private var noticeToast = DsToastState()

    var body: some View {
        Group {
            switch appState.root {
            case .splash:
                LaunchSplashView()
            case .startupError:
                StartupErrorView {
                    appState.start()
                }
            case .auth:
                AuthFlowView(
                    authService: LiveAuthService(),
                    roleStore: UserDefaultsRoleStore(),
                    savedRole: appState.signupRole,
                    sessionExpired: appState.notice == .expired,
                    accountWithdrawn: appState.notice == .withdrawn
                )
            case .creator(let identity):
                CreatorMainView(appState: appState)
                    .id("signed-in:\(identity.memberID):\(identity.role.rawValue)")
            case .provider(let identity):
                ProviderMainView(appState: appState)
                    .id("signed-in:\(identity.memberID):\(identity.role.rawValue)")
            }
        }
        .tint(DsColor.text)
        .background(DsColor.bg.ignoresSafeArea())
        .dsToast(noticeToast, bottomPadding: 64)
        .task(id: appState.notice) {
            if appState.notice == .providerSpaceLink {
                noticeToast.show(RoutingNotice.providerSpaceLink.message, tone: .error)
                appState.dismissNotice()
            }
        }
    }
}

private struct StartupErrorView: View {
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: DsSpace.gutter) {
                    DsAppIcon()
                    VStack(alignment: .leading, spacing: DsSpace.sm) {
                        Text("저장된 정보를 불러오지 못했어요")
                            .dsTypography(DsType.display)
                            .foregroundStyle(DsColor.text)
                            .accessibilityAddTraits(.isHeader)
                        Text("잠시 후 다시 시도해 주세요")
                            .dsTypography(DsType.body)
                            .foregroundStyle(DsColor.textSub)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 48)
                .padding(.bottom, DsSpace.gutter)
            }

            VStack(spacing: DsSpace.sm) {
                DsPrimaryButton("다시 시도", action: onRetry)
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(DsColor.bg.ignoresSafeArea())
    }
}

private struct LaunchSplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startedAt: Date?
    @State private var elapsed: Double = 0

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    private func easeOut(_ p: Double) -> Double {
        let clamped = min(max(p, 0), 1)
        return 1 - pow(1 - clamped, 2.2)
    }

    private func easeOutBack(_ p: Double) -> Double {
        let t = min(max(p, 0), 1)
        let c1 = 1.70158
        let c3 = c1 + 1
        return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
    }

    private func phase(_ t: Double, _ start: Double, _ end: Double, back: Bool = false) -> Double {
        let p = min(max((t - start) / (end - start), 0), 1)
        return back ? easeOutBack(p) : easeOut(p)
    }

    var body: some View {
        let t = reduceMotion ? 1.2 : elapsed
        let burstScale = 1.0 + 1.6 * phase(t, 0.2, 1.0)
        let burstAlpha = t < 0.3
            ? min(max((t - 0.2) / 0.1, 0), 1)
            : max(0, 1.0 - phase(t, 0.3, 1.0))
        let iconScale = reduceMotion ? 1.0 : (0.6 + 0.4 * phase(t, 0.0, 0.6, back: true))
        let iconAlpha = reduceMotion ? 1.0 : phase(t, 0.0, 0.3)
        let taglineAlpha = reduceMotion ? 1.0 : phase(t, 0.45, 0.9)
        let taglineRise = reduceMotion ? 0.0 : (12.0 * (1.0 - phase(t, 0.45, 0.9)))
        let loadingAlpha = reduceMotion ? 1.0 : phase(t, 0.8, 1.1)
        let footerAlpha = reduceMotion ? 1.0 : phase(t, 0.9, 1.2)

        GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    Spacer(minLength: max(16, (proxy.size.height - 290) * 224 / 464))

                    VStack(spacing: 0) {
                        ZStack {
                            if !reduceMotion {
                                Circle()
                                    .fill(DsColor.point.opacity(0.18))
                                    .frame(width: 112, height: 112)
                                    .scaleEffect(burstScale)
                                    .opacity(burstAlpha)
                            }
                            DsAppIcon(size: 112)
                                .scaleEffect(iconScale)
                                .opacity(iconAlpha)
                        }

                        Spacer().frame(height: 16)

                        Text("비어 있던 시흥의 상가를\n창작과 활기로 다시 채워요")
                            .dsTypography(DsType.body)
                            .foregroundStyle(DsColor.textSub)
                            .multilineTextAlignment(.center)
                            .opacity(taglineAlpha)
                            .offset(y: taglineRise)

                        Spacer().frame(height: 48)

                        HStack(spacing: 8) {
                            DsSpinner(size: 16, color: DsColor.point, lineWidth: 2)
                            Text("공간 정보를 불러오는 중")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                        .opacity(loadingAlpha)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, DsSpace.gutter)

                    Spacer(minLength: 24)

                    Text("시흥시 유휴 상가 활성화 프로젝트 · v\(appVersion)")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, DsSpace.gutter)
                        .padding(.bottom, 40)
                        .opacity(footerAlpha)
                }
                .frame(minHeight: proxy.size.height)
            }
        }
        .background(DsColor.bg.ignoresSafeArea())
        .task {
            guard !reduceMotion else { return }
            let start = Date()
            startedAt = start
            while !Task.isCancelled {
                elapsed = Date().timeIntervalSince(start)
                if elapsed >= 2.0 { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
        }
    }
}

private struct CreatorMainView: View {
    @Bindable var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @State private var requestedActivityTab: Int?
    @State private var unreadBadge = UnreadBadgeStore()

    private var openInbox: () -> Void {
        {
            appState.creatorTab = .home
            appState.homePath = [.inbox]
        }
    }

    var body: some View {
        TabView(selection: $appState.creatorTab) {
            CreatorHomeView()
                .tabItem { Label(CreatorTab.home.title, image: CreatorTab.home.icon.drawableName) }
                .tag(CreatorTab.home)

            CommunityFeedView(onNotifications: openInbox)
                .tabItem { Label(CreatorTab.community.title, image: CreatorTab.community.icon.drawableName) }
                .tag(CreatorTab.community)

            ChatListView(
                role: .creator,
                onBrowseSpaces: { appState.creatorTab = .home },
                exploreRouter: appState
            )
            .tabItem { Label(CreatorTab.chat.title, image: CreatorTab.chat.icon.drawableName) }
            .badge(unreadBadge.count > 0 ? CommonRoleLabels.unreadLabel(unreadBadge.count) : nil)
            .tag(CreatorTab.chat)

            MyActivityView(
                requestedTabIndex: $requestedActivityTab,
                onNotifications: openInbox,
                onBrowseSpaces: { appState.creatorTab = .home },
                onOpenSpace: { spaceId in
                    appState.creatorTab = .home
                    appState.homePath = [.spaceDetail(spaceId)]
                },
                onOpenApplication: { applicationId in
                    appState.creatorTab = .home
                    appState.homePath = [.application(applicationId)]
                }
            )
            .tabItem { Label(CreatorTab.activity.title, image: CreatorTab.activity.icon.drawableName) }
            .tag(CreatorTab.activity)

            MyPageView(
                role: .creator,
                onSwitchRole: { appState.switchRole() },
                onOpenApplications: {
                    requestedActivityTab = 0
                    appState.creatorTab = .activity
                },
                onOpenFavorites: {
                    requestedActivityTab = 1
                    appState.creatorTab = .activity
                },
                onOpenReviews: {
                    requestedActivityTab = 2
                    appState.creatorTab = .activity
                },
                onOpenChats: { appState.creatorTab = .chat }
            )
            .tabItem { Label(CreatorTab.my.title, image: CreatorTab.my.icon.drawableName) }
            .tag(CreatorTab.my)
        }
        .tint(DsColor.text)
        .dsStableTabBar()
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await unreadBadge.pollLoop()
        }
    }
}

private struct ProviderMainView: View {
    @Bindable var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @State private var unreadBadge = UnreadBadgeStore()

    var body: some View {
        ProviderWorkspace(appState: appState) { model, selection in
            TabView(selection: selection) {
                NavigationStack(path: Bindable(model).mySpaceStack) {
                    ProviderSpacesView(model: model) { id in
                        model.openPending(id)
                        appState.providerTab = .requests
                    }
                    .navigationBarTitleDisplayMode(.inline)
                    .dsToolbarMinimizeOnScroll()
                    .providerDestinations(model: model, appState: appState)
                }
                .tabItem { Label(ProviderTab.mySpace.title, image: ProviderTab.mySpace.icon.drawableName) }
                .tag(ProviderTab.mySpace)

                NavigationStack(path: Bindable(model).requestsStack) {
                    ReceivedRequestsView(model: model)
                        .navigationTitle(ProviderTab.requests.title)
                        .navigationBarTitleDisplayMode(.inline)
                        .dsToolbarMinimizeOnScroll()
                        .providerDestinations(model: model, appState: appState)
                }
                .tabItem { Label(ProviderTab.requests.title, image: ProviderTab.requests.icon.drawableName) }
                .tag(ProviderTab.requests)

                ChatListView(
                    role: .provider,
                    onBrowseSpaces: { selection.wrappedValue = .mySpace },
                    onOpenSpace: { spaceId in
                        selection.wrappedValue = .mySpace
                        model.push(.spaceInfo(spaceId))
                    }
                )
                .tabItem { Label(ProviderTab.chat.title, image: ProviderTab.chat.icon.drawableName) }
                .badge(unreadBadge.count > 0 ? CommonRoleLabels.unreadLabel(unreadBadge.count) : nil)
                .tag(ProviderTab.chat)

                MyPageView(
                    role: .provider,
                    onSwitchRole: { appState.switchRole() },
                    onOpenApplications: { selection.wrappedValue = .requests },
                    onOpenChats: { selection.wrappedValue = .chat }
                )
                .tabItem { Label(ProviderTab.my.title, image: ProviderTab.my.icon.drawableName) }
                .tag(ProviderTab.my)
            }
            .tint(DsColor.text)
            .dsStableTabBar()
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await unreadBadge.pollLoop()
            }
        }
    }
}
