import SwiftUI

struct AccountInfoView: View {
    private let externalProfile: CommonMyProfile
    private let openWithdrawOnStart: Bool
    private let onBack: () -> Void
    private let onWithdrawn: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var viewModel: AccountInfoViewModel
    @State private var currentPassword = ""
    @State private var newPassword = ""
    @State private var withdrawPassword = ""
    @State private var confirmWithdraw: Bool

    init(
        profile: CommonMyProfile,
        service: any AccountServiceProtocol = LiveAccountService(),
        openWithdrawOnStart: Bool = false,
        onBack: @escaping () -> Void,
        onWithdrawn: @escaping () -> Void = {}
    ) {
        self.externalProfile = profile
        self.openWithdrawOnStart = openWithdrawOnStart
        self.onBack = onBack
        self.onWithdrawn = onWithdrawn
        _viewModel = State(initialValue: AccountInfoViewModel(profile: profile, service: service))
        _confirmWithdraw = State(initialValue: openWithdrawOnStart)
    }

    var body: some View {
        Group {
            switch viewModel.event {
            case .passwordChanged:
                DsStatusScreen(
                    topTitle: "비밀번호 변경",
                    icon: .check,
                    tone: .positive,
                    title: "비밀번호를 바꿨어요",
                    message: "다음 로그인부터 새 비밀번호를 써 주세요.",
                    primaryLabel: "계정 정보로",
                    onPrimary: {
                        currentPassword = ""
                        newPassword = ""
                        viewModel.consumeEvent()
                    },
                    onBack: {
                        currentPassword = ""
                        newPassword = ""
                        viewModel.consumeEvent()
                    }
                )
            case .withdrawn:
                DsStatusScreen(
                    topTitle: "회원 탈퇴",
                    icon: .check,
                    tone: .positive,
                    title: "탈퇴 신청을 받았어요",
                    message: "탈퇴 신청이 접수됐어요.",
                    primaryLabel: "시작 화면으로",
                    onPrimary: onWithdrawn,
                    onBack: onWithdrawn
                )
            default:
                mainContent
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .onChange(of: externalProfile) { _, updated in
            viewModel.syncProfile(updated)
        }
    }

    private var mainContent: some View {
        let currentBinding = Binding<String>(
            get: { currentPassword },
            set: {
                currentPassword = $0
                viewModel.clearPasswordError()
            }
        )
        let newBinding = Binding<String>(
            get: { newPassword },
            set: {
                newPassword = $0
                viewModel.clearPasswordError()
            }
        )
        let deletionURL = LegalConfig.accountDeletionURL

        return DsSubScreen(title: "계정 정보", onBack: onBack) {
            Spacer().frame(height: 16)
            DsInfoBox {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("현재 로그인 계정")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                        Text(viewModel.profile.loginId)
                            .dsTypography(DsType.titleL)
                            .foregroundStyle(DsColor.text)
                    }
                    Spacer()
                    if let role = viewModel.profile.role {
                        Text(CommonRoleLabels.shortRoleLabel(role))
                            .dsTypography(DsType.labelBold)
                            .foregroundStyle(DsColor.text)
                    }
                }
                Spacer().frame(height: 8)
                Text("가입 번호 \(viewModel.profile.maskedPhone)")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }

            Spacer().frame(height: 24)
            DsSectionLabel("비밀번호 변경")
            DsInputField(
                text: currentBinding,
                label: "현재 비밀번호",
                placeholder: "현재 비밀번호",
                isSecure: true
            )
            Spacer().frame(height: 16)
            DsInputField(
                text: newBinding,
                label: "새 비밀번호",
                placeholder: "8~64자, 영문·숫자 포함",
                helper: viewModel.passwordError ?? "아이디와 다른 비밀번호를 써 주세요",
                isError: viewModel.passwordError != nil,
                isSecure: true
            )
            Spacer().frame(height: 12)
            DsButton(
                "비밀번호 변경",
                style: .secondary,
                enabled: !currentPassword.isEmpty && !newPassword.isEmpty && !viewModel.busy
            ) {
                Task { await viewModel.changePassword(current: currentPassword, new: newPassword) }
            }

            Spacer().frame(height: 32)
            DsListRow(
                "회원 탈퇴",
                subtitle: "확정된 예약이 없을 때 탈퇴할 수 있어요",
                titleColor: DsColor.danger,
                divider: deletionURL != nil,
                onClick: {
                    confirmWithdraw = true
                }
            )

            if let deletionURL {
                DsListRow(
                    "앱 밖에서 계정 삭제 안내",
                    subtitle: "웹에서 계정·데이터 삭제 요청 열기",
                    divider: false,
                    onClick: {
                        openURL(deletionURL)
                    }
                )
            }
        }
        .overlay {
            withdrawDialogs
        }
        .overlay {
            DsSubmittingOverlay(visible: viewModel.busy)
        }
    }

    @ViewBuilder
    private var withdrawDialogs: some View {
        if confirmWithdraw {
            DsDialog(
                title: "탈퇴를 신청할까요?",
                message: "탈퇴하면 이메일·이름·연락처가 즉시 지워지고 이 계정을 더 이상 쓸 수 없어요. 진행 중인 신청이나 확정된 예약이 있으면 탈퇴할 수 없어요.",
                confirmLabel: "탈퇴 신청",
                destructive: true,
                confirmEnabled: !withdrawPassword.isEmpty,
                onConfirm: {
                    let pw = withdrawPassword
                    withdrawPassword = ""
                    confirmWithdraw = false
                    Task { await viewModel.withdraw(password: pw) }
                },
                onDismiss: {
                    withdrawPassword = ""
                    confirmWithdraw = false
                }
            ) {
                DsInputField(
                    text: $withdrawPassword,
                    label: "현재 비밀번호",
                    placeholder: "현재 비밀번호",
                    isSecure: true
                )
            }
        } else if viewModel.event == .withdrawWrongPassword {
            DsDialog(
                title: "비밀번호가 맞지 않아요",
                message: "탈퇴는 처리되지 않았어요. 비밀번호를 확인하고 다시 신청해 주세요.",
                confirmLabel: "확인",
                dismissLabel: nil,
                onConfirm: { viewModel.consumeEvent() },
                onDismiss: { viewModel.consumeEvent() }
            )
        } else if viewModel.event == .withdrawUnavailable {
            DsDialog(
                title: "탈퇴를 처리하지 못했어요",
                message: "서버에서 처리 결과를 받지 못했어요. 연결을 확인하고 다시 시도해 주세요.",
                confirmLabel: "확인",
                dismissLabel: nil,
                onConfirm: { viewModel.consumeEvent() },
                onDismiss: { viewModel.consumeEvent() }
            )
        } else if viewModel.event == .withdrawBlocked {
            DsDialog(
                title: "진행 중인 신청이나 확정된 예약이 있어 탈퇴할 수 없어요",
                message: "신청이나 예약을 마무리하거나 취소한 뒤 다시 신청해 주세요.",
                confirmLabel: "확인",
                dismissLabel: nil,
                onConfirm: { viewModel.consumeEvent() },
                onDismiss: { viewModel.consumeEvent() }
            )
        }
    }
}
