import SwiftUI

struct MyPageView: View {
    private enum Route: Hashable {
        case settings
        case accountInfo(withdraw: Bool)
        case profile
        case dnd
        case notices
        case noticeDetail(String)
        case faq
        case inquiry
        case inquiryHistory
        case inquiryDetail(Int64)
        case blockedUsers
        case myReports
        case myReportDetail(String)
        case document(LegalDocument)
        case licenses
        case permissions
    }

    let role: AccountRole
    let onSwitchRole: () -> Void
    let onLoggedOut: () -> Void
    let onOpenApplications: () -> Void
    let onOpenFavorites: (() -> Void)?
    let onOpenReviews: (() -> Void)?
    let onOpenChats: () -> Void

    private let accountService: any AccountServiceProtocol
    private let supportService: any CommonSupportServiceProtocol

    @State private var viewModel: MyPageViewModel
    @State private var path: [Route] = []

    init(
        role: AccountRole,
        onSwitchRole: @escaping () -> Void = {},
        onLoggedOut: @escaping () -> Void = {},
        onOpenApplications: @escaping () -> Void = {},
        onOpenFavorites: (() -> Void)? = nil,
        onOpenReviews: (() -> Void)? = nil,
        onOpenChats: @escaping () -> Void = {}
    ) {
        self.role = role
        self.onSwitchRole = onSwitchRole
        self.onLoggedOut = onLoggedOut
        self.onOpenApplications = onOpenApplications
        self.onOpenFavorites = onOpenFavorites
        self.onOpenReviews = onOpenReviews
        self.onOpenChats = onOpenChats
        let accountService = AppServices.account
        self.accountService = accountService
        self.supportService = AppServices.support
        _viewModel = State(initialValue: MyPageViewModel(role: role, service: accountService))
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    profileHeader

                    if viewModel.loadFailed && viewModel.profile.name.isEmpty {
                        DsInfoBox {
                            Text("프로필 정보를 불러오지 못했어요")
                                .dsTypography(DsType.labelBold)
                                .foregroundStyle(DsColor.text)
                            Text("연결 상태를 확인한 뒤 다시 시도해 주세요.")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                            Spacer().frame(height: 8)
                            DsButton("다시 시도", style: .secondary) {
                                Task { await viewModel.refresh() }
                            }
                        }
                        .padding(.horizontal, DsSpace.gutter)
                        .padding(.bottom, 16)
                    }

                    quickTilesRow

                    Rectangle()
                        .fill(DsColor.surface)
                        .frame(maxWidth: .infinity)
                        .frame(height: 8)
                        .padding(.top, 16)

                    VStack(spacing: 0) {
                        myMenuRow(icon: .user, label: "프로필 관리") {
                            path.append(.profile)
                        }
                        myMenuRow(icon: .mega, label: "공지사항") {
                            path.append(.notices)
                        }
                        myMenuRow(icon: .help, label: "자주 묻는 질문") {
                            path.append(.faq)
                        }
                        myMenuRow(icon: .chat, label: "1:1 문의") {
                            path.append(.inquiry)
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(.top, 8)
            }
            .dsScrollEdgeEffect(.all)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DsColor.bg.ignoresSafeArea())
            .navigationTitle("마이")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        path.append(.settings)
                    } label: {
                        Label("설정", systemImage: "gearshape")
                    }
                }
            }
            .dsToolbarMinimizeOnScroll()
            .navigationDestination(for: Route.self) { route in
                destinationView(for: route)
            }
            .onAppear {
                Task {
                    if viewModel.profile.name.isEmpty || viewModel.loadFailed {
                        await viewModel.refresh()
                    }
                }
            }
            .task {
                ThemeModeStore.shared.applyWindowStyle()
                if viewModel.profile.name.isEmpty || viewModel.loadFailed {
                    await viewModel.refresh()
                }
            }
        }
    }

    private var profileHeader: some View {
        let profile = viewModel.profile
        let subtitle = [
            profile.region.isEmpty ? nil : profile.region,
            profile.joinedAt.isEmpty ? nil : "가입일 \(profile.joinedAt)",
        ].compactMap { $0 }.joined(separator: " · ")

        return HStack(spacing: 14) {
            DsAvatar(
                initial: String(profile.name.prefix(1)),
                size: 60,
                photoURL: profile.photoURL
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(profile.name)
                        .dsTypography(DsType.headingL)
                        .foregroundStyle(DsColor.text)
                    if let displayRole = profile.role {
                        Text(CommonRoleLabels.shortRoleLabel(displayRole))
                            .dsTypography(DsType.captionBold)
                            .foregroundStyle(DsColor.pointText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(DsColor.pointTint, in: Capsule())
                    }
                }
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                path.append(.accountInfo(withdraw: false))
            } label: {
                HStack(spacing: 2) {
                    Text("계정 정보")
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(DsColor.textSub)
                    DsIcon(.chevronRight, size: 14, color: DsColor.textSub)
                }
                .padding(.leading, 4)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 8))
        }
        .padding(.horizontal, DsSpace.gutter)
        .padding(.top, 4)
        .padding(.bottom, 20)
    }

    private var quickTilesRow: some View {
        let tiles = CommonRoleLabels.quickTiles(
            role: viewModel.profile.role ?? role,
            hasFavorites: onOpenFavorites != nil,
            hasReviews: onOpenReviews != nil
        )
        return HStack(spacing: DsSpace.sm) {
            ForEach(tiles, id: \.kind) { tile in
                switch tile.kind {
                case .applications:
                    quickTile(icon: .doc, label: tile.label, action: onOpenApplications)
                case .favorites:
                    quickTile(icon: .heart, label: tile.label, action: onOpenFavorites ?? {})
                case .reviews:
                    quickTile(icon: .star, label: tile.label, action: onOpenReviews ?? {})
                case .chats:
                    quickTile(icon: .chat, label: tile.label, action: onOpenChats)
                }
            }
        }
        .padding(.horizontal, DsSpace.gutter)
    }

    private func quickTile(icon: DsIconName, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                DsIcon(icon, size: 24, color: DsColor.text)
                Text(label)
                    .dsTypography(DsType.captionStrong)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: 16))
    }

    private func myMenuRow(icon: DsIconName, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                DsIcon(icon, size: 20, color: DsColor.textSub)
                Text(label)
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                DsIcon(.chevronRight, size: 16, color: DsColor.lineStrong)
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
    }

    @ViewBuilder
    private func destinationView(for route: Route) -> some View {
        switch route {
        case .settings:
            SettingsView(
                profile: viewModel.profile,
                service: accountService,
                onBack: { popRoute() },
                onProfile: { path.append(.profile) },
                onAccountInfo: { path.append(.accountInfo(withdraw: false)) },
                onDnd: { path.append(.dnd) },
                onAppPermissions: { path.append(.permissions) },
                onBlocked: { path.append(.blockedUsers) },
                onMyReports: { path.append(.myReports) },
                onNotices: { path.append(.notices) },
                onFaq: { path.append(.faq) },
                onInquiry: { path.append(.inquiry) },
                onDocument: { doc in path.append(.document(doc)) },
                onLicenses: { path.append(.licenses) },
                onWithdraw: { path.append(.accountInfo(withdraw: true)) },
                onLoggedOut: onLoggedOut,
                onSwitchRole: onSwitchRole
            )
        case .dnd:
            DndView(
                profile: viewModel.profile,
                service: accountService,
                onBack: { popRoute() }
            )
        case .accountInfo(let withdraw):
            AccountInfoView(
                profile: viewModel.profile,
                service: accountService,
                openWithdrawOnStart: withdraw,
                onBack: { popRoute() },
                onWithdrawn: onLoggedOut
            )
        case .profile:
            ProfileView(
                profile: viewModel.profile,
                service: accountService,
                onProfileUpdated: { updated in
                    viewModel.applyProfile(updated)
                },
                onBack: { popRoute() }
            )
        case .notices:
            NoticesView(
                service: supportService,
                onBack: { popRoute() },
                onOpen: { id in path.append(.noticeDetail(id)) }
            )
        case .noticeDetail(let id):
            NoticeDetailView(
                noticeId: id,
                service: supportService,
                onBack: { popRoute() }
            )
        case .faq:
            FaqView(
                service: supportService,
                onBack: { popRoute() }
            )
        case .inquiry:
            InquiryView(
                service: supportService,
                onBack: { popRoute() },
                onOpenHistory: { path.append(.inquiryHistory) }
            )
        case .inquiryHistory:
            InquiryHistoryView(
                service: supportService,
                onBack: { popRoute() },
                onOpenDetail: { id in path.append(.inquiryDetail(id)) }
            )
        case .inquiryDetail(let id):
            InquiryDetailView(
                inquiryId: id,
                service: supportService,
                onBack: { popRoute() }
            )
        case .blockedUsers:
            BlockedUsersView(
                service: supportService,
                onBack: { popRoute() }
            )
        case .myReports:
            MyReportsView(
                service: supportService,
                onBack: { popRoute() },
                onOpenDetail: { id in path.append(.myReportDetail(id)) }
            )
        case .myReportDetail(let id):
            MyReportDetailView(
                reportId: id,
                service: supportService,
                onBack: { popRoute() }
            )
        case .document(let doc):
            LegalDocumentView(document: doc) {
                popRoute()
            }
            .toolbar(.hidden, for: .tabBar)
        case .licenses:
            LicensesView(onBack: { popRoute() })
        case .permissions:
            PermissionGuideView(
                onBack: { popRoute() },
                onBrowseWithout: { popRoute() }
            )
            .toolbar(.hidden, for: .tabBar)
        }
    }

    private func popRoute() {
        if !path.isEmpty {
            path.removeLast()
        }
    }
}
