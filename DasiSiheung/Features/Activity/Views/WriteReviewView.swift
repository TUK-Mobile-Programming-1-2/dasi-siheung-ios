import SwiftUI

/// ACT-02 후기 쓰기 · 수정 화면.
struct WriteReviewView: View {
    @State private var viewModel: WriteReviewViewModel
    private let onBack: () -> Void
    private let onSpaceReviews: (String) -> Void
    private let onApplications: () -> Void

    init(
        applicationId: String,
        reviewId: String? = nil,
        preloadedReview: ActivityMyReview? = nil,
        service: any ActivityServiceProtocol = LiveActivityService(),
        onBack: @escaping () -> Void,
        onSpaceReviews: @escaping (String) -> Void,
        onApplications: @escaping () -> Void
    ) {
        self._viewModel = State(
            initialValue: WriteReviewViewModel(
                applicationId: applicationId,
                reviewId: reviewId,
                preloadedReview: preloadedReview,
                service: service
            )
        )
        self.onBack = onBack
        self.onSpaceReviews = onSpaceReviews
        self.onApplications = onApplications
    }

    var body: some View {
        Group {
            switch viewModel.phase {
            case .done:
                let spaceId = viewModel.application.dataOrNil?.spaceId ?? ""
                DsStatusScreen(
                    topTitle: "후기 등록",
                    icon: .check,
                    tone: .positive,
                    title: viewModel.isEdit ? "후기를 수정했어요" : "후기를 등록했어요",
                    message: "남겨 주신 경험이 다음 창작자의\n공간 선택에 도움이 돼요.",
                    primaryLabel: "이용 후기 보기",
                    onPrimary: { onSpaceReviews(spaceId) },
                    onBack: onBack,
                    secondaryLabel: "신청 내역 보기",
                    onSecondary: onApplications
                )
            case .failed:
                DsStatusScreen(
                    topTitle: "후기 등록",
                    icon: .wifiOff,
                    tone: .negative,
                    title: "후기를 등록하지 못했어요",
                    message: "입력한 내용은 그대로 남아 있어요.\n연결 상태를 확인하고 다시 시도해 주세요.",
                    primaryLabel: "다시 등록하기",
                    onPrimary: { viewModel.submit() },
                    onBack: { viewModel.backToEditing() },
                    secondaryLabel: "후기 수정하기",
                    onSecondary: { viewModel.backToEditing() }
                )
            case .editing, .submitting:
                ZStack {
                    DsSubScreen(
                        title: viewModel.isEdit ? "후기 수정" : "후기 쓰기",
                        onBack: onBack,
                        bottomBar: {
                            DsButton(
                                viewModel.isEdit ? "수정 완료" : "후기 등록",
                                enabled: viewModel.canSubmit
                            ) {
                                viewModel.submit()
                            }
                            Text(
                                viewModel.draft.canSubmit
                                    ? "이용 완료 확인 · 바로 등록할 수 있어요"
                                    : "별점과 \(ReviewRules.minLength)자 이상 후기를 써 주세요"
                            )
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                            .frame(maxWidth: .infinity, alignment: .center)
                        }
                    ) {
                        formContent
                    }
                    .overlay {
                        DsSubmittingOverlay(
                            visible: viewModel.phase == .submitting || viewModel.isLoadingEditData
                        )
                    }
                }
            }
        }
        .toolbar(.hidden, for: .tabBar)
    }

    @ViewBuilder
    private var formContent: some View {
        if viewModel.application.isFailed || (viewModel.isEdit && viewModel.existingReviewLoadFailed) {
            DsErrorState(
                message: "연결 상태를 확인하고 다시 시도해 주세요.",
                title: viewModel.application.isFailed ? "이용 정보를 불러오지 못했어요" : "후기를 불러오지 못했어요",
                onRetry: { viewModel.retryApplication() }
            )
            .padding(.top, 48)
        } else {
            let draft = viewModel.draft
            let trimmedLength = draft.text.trimmingCharacters(in: .whitespacesAndNewlines).count
            let countString = draft.text.count.formatted(.number.locale(Locale(identifier: "ko_KR")))
            let maxString = ReviewRules.maxLength.formatted(.number.locale(Locale(identifier: "ko_KR")))
            let minOk = trimmedLength >= ReviewRules.minLength

            VStack(alignment: .leading, spacing: 20) {
                spaceSummaryBox
                    .padding(.top, 8)

                ratingPicker(rating: draft.rating)

                VStack(alignment: .trailing, spacing: 6) {
                    DsInputField(
                        text: Binding(
                            get: { viewModel.draft.text },
                            set: { viewModel.setText($0) }
                        ),
                        label: "후기 (필수)",
                        placeholder: "설비, 채광, 주변 유동 인구처럼 다음 창작자에게 도움이 될 이야기를 들려주세요.",
                        singleLine: false,
                        minHeight: 120
                    )
                    Text(
                        minOk
                            ? "✓ \(countString) / \(maxString)자"
                            : "\(countString) / \(maxString)자 · \(ReviewRules.minLength)자 이상"
                    )
                    .dsTypography(DsType.caption)
                    .foregroundStyle(minOk ? DsColor.text : DsColor.textSub)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("이런 내용이 특히 도움돼요")
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(DsColor.text)
                    Text("실제 크기와 동선, 테이블 배치 · 채광·소음·주차 · 제공자 응대")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 14)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
            }
            .padding(.bottom, 16)
        }
    }

    private var spaceSummaryBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch viewModel.application {
            case .loaded(let app):
                HStack(spacing: 4) {
                    DsIcon(.shield, size: 16, color: DsColor.text)
                    Text("이용 완료 확인됨")
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(DsColor.text)
                }
                Text(app.spaceName)
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                Text("\(CommonFormatters.ymd(app.startDate)) · \(app.days)일 이용")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            case .skeleton:
                DsSkeleton(.line)
                    .frame(width: 100, height: 12)
                DsSkeleton(.line)
                    .frame(height: 16)
                    .padding(.trailing, 80)
                DsSkeleton(.line)
                    .frame(width: 120, height: 12)
            case .pending, .failed:
                Spacer().frame(height: 64)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DsSpace.gutter)
        .padding(.vertical, 14)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))
    }

    private func ratingPicker(rating: Int) -> some View {
        VStack(spacing: 8) {
            Text("공간은 어떠셨나요?")
                .dsTypography(DsType.title)
                .foregroundStyle(DsColor.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 0) {
                ForEach(1...5, id: \.self) { star in
                    Button {
                        viewModel.setRating(star)
                    } label: {
                        DsIcon(
                            star <= rating ? .starFill : .star,
                            size: 32,
                            color: star <= rating ? DsColor.star : DsColor.line
                        )
                        .frame(width: 48, height: 48)
                        .contentShape(Circle())
                    }
                    .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                    .accessibilityLabel("별 \(star)점")
                    .accessibilityAddTraits(rating == star ? .isSelected : [])
                }
            }

            Text(
                rating > 0
                    ? "\(rating)점 · \(ReviewRules.ratingWords[rating] ?? "")"
                    : "별점을 골라 주세요"
            )
            .dsTypography(DsType.label)
            .foregroundStyle(rating > 0 ? DsColor.text : DsColor.textSub)
        }
        .frame(maxWidth: .infinity)
    }
}
