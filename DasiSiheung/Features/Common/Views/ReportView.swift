import SwiftUI

struct ReportView: View {
    private let onBack: () -> Void
    private let onMyReports: () -> Void

    @State private var viewModel: ReportViewModel

    init(
        target: CommonReportTarget,
        service: (any CommonSupportServiceProtocol)? = nil,
        onBack: @escaping () -> Void,
        onMyReports: @escaping () -> Void = {}
    ) {
        self.onBack = onBack
        self.onMyReports = onMyReports
        _viewModel = State(
            initialValue: ReportViewModel(
                target: target,
                service: service ?? LiveSupportService()
            )
        )
    }

    var body: some View {
        Group {
            switch viewModel.phase {
            case .done:
                DsStatusScreen(
                    topTitle: "신고하기",
                    icon: .check,
                    tone: .positive,
                    title: "신고를 접수했어요",
                    message: "운영팀이 내용을 확인한 뒤\n필요한 조치를 진행해요.",
                    primaryLabel: "확인",
                    onPrimary: onBack,
                    onBack: onBack,
                    secondaryLabel: "내 신고 내역 보기",
                    onSecondary: onMyReports
                )
            case .failed:
                DsStatusScreen(
                    topTitle: "신고하기",
                    icon: .close,
                    tone: .negative,
                    title: "신고를 보내지 못했어요",
                    message: "입력한 내용은 그대로 남아 있어요.\n연결 상태를 확인하고 다시 시도해 주세요.",
                    primaryLabel: "다시 보내기",
                    onPrimary: { Task { await viewModel.submit() } },
                    onBack: { viewModel.backToEditing() },
                    secondaryLabel: "내용 확인",
                    onSecondary: { viewModel.backToEditing() }
                )
            case .editing, .sending:
                formBody
                    .overlay {
                        DsSubmittingOverlay(visible: viewModel.phase == .sending)
                    }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }

    private var formBody: some View {
        let isDetailBlank = viewModel.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let detailBinding = Binding(
            get: { viewModel.detail },
            set: { viewModel.onDetail($0) }
        )

        return DsSubScreen(
            title: "신고하기",
            onBack: onBack,
            bottomBar: {
                DsButton("신고 제출", enabled: viewModel.canSubmit) {
                    Task { await viewModel.submit() }
                }
            }
        ) {
            Spacer().frame(height: 16)
            DsInfoBox {
                Text("신고 대상 · \(CommonReportCatalog.targetKindLabel(for: viewModel.target.kind)) 번호 \(viewModel.target.id)")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                Text(viewModel.target.title)
                    .dsTypography(DsType.headingL)
                    .foregroundStyle(DsColor.text)
            }

            Spacer().frame(height: 16)
            Text("신고 사유 (필수)")
                .dsTypography(DsType.captionStrong)
                .foregroundStyle(DsColor.textSub)
            Spacer().frame(height: 16)

            VStack(spacing: 8) {
                ForEach(Array(viewModel.reasons.enumerated()), id: \.element.id) { index, reason in
                    DsSelectOption(
                        title: reason.title,
                        description: reason.description.isEmpty ? nil : reason.description,
                        selected: viewModel.selectedReasonIndex == index
                    ) {
                        viewModel.selectReason(index)
                    }
                }
            }

            Spacer().frame(height: 16)
            DsInputField(
                text: detailBinding,
                label: "자세한 내용 (최대 1,000자)",
                placeholder: "실제와 다르거나 부적절한 내용을 적어 주세요.",
                helper: isDetailBlank ? "내용을 입력하면 제출할 수 있어요" : "✓ 필수 항목을 모두 입력했어요",
                helperColor: isDetailBlank ? DsColor.textSub : DsColor.text,
                singleLine: false,
                minHeight: 96
            )

            Spacer().frame(height: 16)
            Text("허위 신고는 운영 규정에 따라 이용이 제한될 수 있어요.")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Spacer().frame(height: 16)
        }
    }
}
