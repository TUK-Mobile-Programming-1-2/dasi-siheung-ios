import SwiftUI

struct SettingsView: View {
    private enum ActiveDialog: Equatable {
        case logout
        case switchAccount
        case clearCache
    }

    private let profile: CommonMyProfile
    private let appVersion: String
    private let onBack: () -> Void
    private let onProfile: () -> Void
    private let onAccountInfo: () -> Void
    private let onAppPermissions: () -> Void
    private let onBlocked: () -> Void
    private let onMyReports: () -> Void
    private let onNotices: () -> Void
    private let onFaq: () -> Void
    private let onInquiry: () -> Void
    private let onDocument: (LegalDocument) -> Void
    private let onLicenses: () -> Void
    private let onWithdraw: () -> Void
    private let onLoggedOut: () -> Void
    private let onSwitchRole: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(AppState.self) private var appState: AppState?

    @State private var viewModel: SettingsViewModel
    @State private var activeDialog: ActiveDialog?
    @State private var switchingAccount = false
    @State private var toast = DsToastState()

    init(
        profile: CommonMyProfile,
        service: any AccountServiceProtocol = AppServices.account,
        appVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0",
        onBack: @escaping () -> Void,
        onProfile: @escaping () -> Void,
        onAccountInfo: @escaping () -> Void,
        onAppPermissions: @escaping () -> Void,
        onBlocked: @escaping () -> Void,
        onMyReports: @escaping () -> Void,
        onNotices: @escaping () -> Void,
        onFaq: @escaping () -> Void,
        onInquiry: @escaping () -> Void,
        onDocument: @escaping (LegalDocument) -> Void,
        onLicenses: @escaping () -> Void = {},
        onWithdraw: @escaping () -> Void,
        onLoggedOut: @escaping () -> Void,
        onSwitchRole: @escaping () -> Void
    ) {
        self.profile = profile
        self.appVersion = appVersion
        self.onBack = onBack
        self.onProfile = onProfile
        self.onAccountInfo = onAccountInfo
        self.onAppPermissions = onAppPermissions
        self.onBlocked = onBlocked
        self.onMyReports = onMyReports
        self.onNotices = onNotices
        self.onFaq = onFaq
        self.onInquiry = onInquiry
        self.onDocument = onDocument
        self.onLicenses = onLicenses
        self.onWithdraw = onWithdraw
        self.onLoggedOut = onLoggedOut
        self.onSwitchRole = onSwitchRole
        _viewModel = State(initialValue: SettingsViewModel(profile: profile, service: service))
    }

    var body: some View {
        let other = SettingsViewModel.switchTarget(for: viewModel.profile.role)
        let supportEmail = LegalConfig.supportEmail
        let themeOptions = ThemeMode.allCases
        let selectedThemeIndex = themeOptions.firstIndex(of: viewModel.themeMode) ?? 0
        let marketingBinding = notificationBinding(get: \.marketing) { copy, v in copy.marketing = v }

        DsSubScreen(title: "설정", onBack: onBack, toast: toast) {
            Spacer().frame(height: 16)

            settingsGroup("계정") {
                DsListRow("프로필 관리", subtitle: "사진·닉네임·소개", onClick: onProfile)
                DsListRow(
                    "계정 정보",
                    subtitle: "로그인 계정·비밀번호",
                    divider: other != nil,
                    onClick: onAccountInfo
                )
                if let other {
                    DsListRow(
                        "계정 전환",
                        subtitle: other == .provider ? "공간 제공자 계정으로 로그인해요" : "창작자 계정으로 로그인해요",
                        divider: false,
                        onClick: {
                            activeDialog = .switchAccount
                        }
                    )
                }
            }

            // iOS는 푸시를 받지 않아서 푸시 종류별 알림과 방해금지는 보여 주지 않는다.
            // 마케팅은 알림 종류가 아니라 서버에 기록되는 수신 동의라서 그대로 두고 언제든 철회할 수 있게 한다.
            settingsGroup("정보 수신") {
                DsListRow("마케팅 정보 수신", subtitle: "이벤트·혜택 소식 (선택)", divider: false) {
                    DsSwitch(isOn: marketingBinding, enabled: true)
                }
            }

            settingsGroup("앱 설정") {
                DsPillSegmented(
                    options: themeOptions.map(\.label),
                    selectedIndex: selectedThemeIndex
                ) { index in
                    if themeOptions.indices.contains(index) {
                        viewModel.setThemeMode(themeOptions[index])
                    }
                }
                Spacer().frame(height: 6)
                Text(viewModel.themeMode.description)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                DsListRow(
                    "캐시 데이터 삭제",
                    subtitle: "이미지·지도 임시 파일",
                    value: CommonFormatters.formatBytes(viewModel.cacheBytes),
                    divider: false,
                    onClick: {
                        activeDialog = .clearCache
                    }
                )
            }

            settingsGroup("개인정보·보안") {
                DsListRow(
                    "앱 권한",
                    subtitle: "위치 (사진은 선택 시에만 접근)",
                    onClick: onAppPermissions
                )
                DsListRow("차단한 사용자", onClick: onBlocked)
                DsListRow("내 신고 내역", divider: false, onClick: onMyReports)
            }

            settingsGroup("고객 지원") {
                DsListRow("공지사항", onClick: onNotices)
                DsListRow("자주 묻는 질문", onClick: onFaq)
                DsListRow("1:1 문의", subtitle: "평일 10:00~18:00 답변", divider: false, onClick: onInquiry)
            }

            settingsGroup("앱 정보") {
                ForEach(LegalDocument.allCases) { doc in
                    DsListRow(doc.title, onClick: {
                        onDocument(doc)
                    })
                }
                DsListRow("오픈소스 라이선스", onClick: onLicenses)
                DsListRow("앱 버전", value: appVersion, divider: supportEmail != nil) {
                    EmptyView()
                }
                if let supportEmail {
                    DsListRow("문의 이메일", value: supportEmail, divider: false, onClick: {
                        if let url = URL(string: "mailto:\(supportEmail)") {
                            openURL(url)
                        }
                    })
                }
            }

            DsListRow("로그아웃", divider: false, onClick: {
                activeDialog = .logout
            }) {
                EmptyView()
            }

            Button(action: onWithdraw) {
                Text("회원 탈퇴")
                    .dsTypography(DsType.caption)
                    .underline()
                    .foregroundStyle(DsColor.textSub)
                    .padding(.vertical, 14)
                    .frame(minHeight: 48, alignment: .leading)
            }
            .buttonStyle(.plain)

            Spacer().frame(height: 24)
        }
        .toolbar(.hidden, for: .tabBar)
        .overlay {
            dialogOverlay(other: other)
        }
        .overlay {
            DsSubmittingOverlay(visible: viewModel.busy || switchingAccount)
        }
        .onChange(of: profile) { _, updated in
            viewModel.syncProfile(updated)
        }
        .onChange(of: viewModel.message) { _, msg in
            if let msg {
                toast.show(msg, tone: .error)
                viewModel.consumeMessage()
            }
        }
        .onAppear {
            viewModel.refreshCache()
            Task {
                await viewModel.refreshNotificationSettings()
            }
        }
        .task {
            viewModel.refreshCache()
            await viewModel.refreshNotificationSettings()
        }
    }

    private func notificationBinding(
        get: @escaping (CommonNotificationSettings) -> Bool,
        set: @escaping (inout CommonNotificationSettings, Bool) -> Void
    ) -> Binding<Bool> {
        Binding(
            get: { get(viewModel.settings) },
            set: { newValue in
                Task {
                    await viewModel.updateNotification { current in
                        var copy = current
                        set(&copy, newValue)
                        return copy
                    }
                }
            }
        )
    }

    @ViewBuilder
    private func settingsGroup<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DsSectionLabel(title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 20)
    }

    @ViewBuilder
    private func dialogOverlay(other: AccountRole?) -> some View {
        switch activeDialog {
        case .logout:
            DsDialog(
                title: "로그아웃할까요?",
                message: "이 기기에서 로그아웃돼요. 다시 쓰려면 이메일과 비밀번호로 로그인해야 해요.",
                confirmLabel: "로그아웃",
                onConfirm: {
                    activeDialog = nil
                    Task {
                        await viewModel.logout(
                            onSignedOut: onLoggedOut,
                            onUnavailable: {
                                toast.show("지금은 로그아웃할 수 없어요. 잠시 뒤 다시 시도해 주세요", tone: .error)
                            }
                        )
                    }
                },
                onDismiss: { activeDialog = nil }
            )
        case .clearCache:
            DsDialog(
                title: "캐시 데이터를 삭제할까요?",
                message: "저장된 이미지·임시 파일 \(CommonFormatters.formatBytes(viewModel.cacheBytes))가 지워져요. 로그인 정보와 내 데이터는 그대로예요.",
                confirmLabel: "삭제",
                destructive: true,
                onConfirm: {
                    activeDialog = nil
                    Task {
                        await viewModel.clearCache()
                        toast.show("캐시 데이터를 삭제했어요")
                    }
                },
                onDismiss: { activeDialog = nil }
            )
        case .switchAccount:
            if let other {
                DsDialog(
                    title: other == .provider ? "공간 제공자 계정으로 전환할까요?" : "창작자 계정으로 전환할까요?",
                    message: "지금 계정에서 로그아웃되고 \(other == .provider ? "공간 제공자" : "창작자") 로그인 화면으로 이동해요. \(CommonRoleLabels.shortRoleLabel(other)) 계정이 없으면 바로 가입할 수 있어요.",
                    confirmLabel: "전환하기",
                    onConfirm: {
                        activeDialog = nil
                        if let appState {
                            Task {
                                switchingAccount = true
                                defer { switchingAccount = false }
                                do {
                                    try await appState.logout(switchAccount: true)
                                } catch {
                                    toast.show("지금은 로그아웃할 수 없어요. 잠시 뒤 다시 시도해 주세요", tone: .error)
                                }
                            }
                        } else {
                            onSwitchRole()
                        }
                    },
                    onDismiss: { activeDialog = nil }
                )
            }
        case nil:
            EmptyView()
        }
    }
}
