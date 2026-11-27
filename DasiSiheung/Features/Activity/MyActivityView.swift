import SwiftUI

enum ActivityRoute: Hashable {
    case writeReview(applicationId: String, reviewId: String?, preloaded: ActivityMyReview?)
    case photoRecord(applicationId: String, spaceName: String, period: String)
}

private struct ApplicationCardSpec {
    let badge: String
    let badgeBackground: Color
    let badgeForeground: Color
    let date: String
    let subtitle: String
    let nextText: String
    let buttonLabel: String
    let buttonStyle: ActivityCardButtonStyle
    let onButton: () -> Void
    var secondaryButtonLabel: String? = nil
    var onSecondaryButton: (() -> Void)? = nil
}

/// ACT-01 / 03 / 04 내 활동 탭 루트 화면.
struct MyActivityView: View {
    @State private var viewModel: ActivityViewModel
    private let service: any ActivityServiceProtocol
    private var requestedTabIndex: Binding<Int?>?
    private let onNotifications: () -> Void
    private let onBrowseSpaces: () -> Void
    private let onOpenSpace: ((Int64) -> Void)?
    private let onOpenApplication: ((Int64) -> Void)?

    @Environment(AppState.self) private var appState: AppState?
    @State private var path: [ActivityRoute] = []

    init(
        requestedTabIndex: Binding<Int?>? = nil,
        onNotifications: @escaping () -> Void = {},
        onBrowseSpaces: @escaping () -> Void = {},
        onOpenSpace: ((Int64) -> Void)? = nil,
        onOpenApplication: ((Int64) -> Void)? = nil
    ) {
        let live = LiveActivityService()
        self.service = live
        self._viewModel = State(initialValue: ActivityViewModel(service: live))
        self.requestedTabIndex = requestedTabIndex
        self.onNotifications = onNotifications
        self.onBrowseSpaces = onBrowseSpaces
        self.onOpenSpace = onOpenSpace
        self.onOpenApplication = onOpenApplication
    }

    init(
        service: any ActivityServiceProtocol,
        requestedTabIndex: Binding<Int?>? = nil,
        onNotifications: @escaping () -> Void = {},
        onBrowseSpaces: @escaping () -> Void = {},
        onOpenSpace: ((Int64) -> Void)? = nil,
        onOpenApplication: ((Int64) -> Void)? = nil
    ) {
        self.service = service
        self._viewModel = State(initialValue: ActivityViewModel(service: service))
        self.requestedTabIndex = requestedTabIndex
        self.onNotifications = onNotifications
        self.onBrowseSpaces = onBrowseSpaces
        self.onOpenSpace = onOpenSpace
        self.onOpenApplication = onOpenApplication
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                VStack(spacing: 0) {
                    ActivityTabs(selected: viewModel.tab) { tab in
                        viewModel.selectTab(tab)
                    }

                    Group {
                        switch viewModel.tab {
                        case .applications:
                            applicationsTab
                        case .favorites:
                            favoritesTab
                        case .reviews:
                            reviewsTab
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .background(DsColor.bg.ignoresSafeArea())
                .dsToast(viewModel.toast, bottomPadding: 16)

                if viewModel.deleteTarget != nil {
                    DsDialog(
                        title: "후기를 삭제할까요?",
                        message: "삭제한 후기는 되돌릴 수 없어요. 이용 완료 후 14일이 지나지 않았다면 다시 쓸 수 있어요.",
                        confirmLabel: "삭제",
                        dismissLabel: "취소",
                        destructive: true,
                        onConfirm: { viewModel.confirmDelete() },
                        onDismiss: { viewModel.requestDelete(nil) }
                    )
                }
            }
            .navigationTitle("내 활동")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onNotifications) {
                        Label("알림", systemImage: "bell")
                    }
                }
            }
            .dsToolbarMinimizeOnScroll()
            .navigationDestination(for: ActivityRoute.self) { route in
                destinationView(for: route)
            }
        }
        .onAppear {
            consumeRequestedTab()
            viewModel.refreshQuietly()
        }
        .onChange(of: requestedTabIndex?.wrappedValue) { _, _ in
            consumeRequestedTab()
        }
        .onChange(of: path) { oldPath, newPath in
            if !oldPath.isEmpty && newPath.isEmpty {
                viewModel.refreshQuietly()
            }
        }
    }

    private func consumeRequestedTab() {
        guard let index = requestedTabIndex?.wrappedValue,
              let target = ActivityTab(rawValue: index) else { return }
        viewModel.selectTab(target)
        requestedTabIndex?.wrappedValue = nil
    }

    // MARK: - ACT-01 신청 내역

    @ViewBuilder
    private var applicationsTab: some View {
        let snapshot = viewModel.state
        switch viewModel.applications {
        case .pending:
            Color.clear
        case .skeleton:
            ScrollView {
                VStack(spacing: 12) {
                    skeletonApplicationCard
                    skeletonApplicationCard
                }
                .padding(DsSpace.gutter)
            }
        case .failed:
            DsErrorState(
                message: "연결 상태를 확인하고 다시 시도해 주세요.",
                title: "신청 내역을 불러오지 못했어요",
                onRetry: { viewModel.retryApplications() }
            )
            .padding(.horizontal, DsSpace.gutter)
        case .loaded(let apps):
            if apps.isEmpty {
                DsStatusBody(
                    icon: .doc,
                    tint: DsColor.textSub,
                    background: DsColor.surface,
                    title: "아직 신청한 공간이 없어요",
                    message: "마음에 드는 공간을 찾아\n이용 신청을 보내 보세요."
                ) {
                    DsButton("공간 둘러보기", style: .secondary, action: onBrowseSpaces)
                        .frame(width: 200)
                }
                .padding(.horizontal, DsSpace.gutter)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(ActivityApplicationFilter.allCases) { filterItem in
                                    let selected = filterItem == viewModel.filter
                                    let count = snapshot.count(filterItem)
                                    filterPill(
                                        label: "\(filterItem.label) \(count)",
                                        selected: selected
                                    ) {
                                        viewModel.selectFilter(filterItem)
                                    }
                                }
                            }
                            .padding(.horizontal, DsSpace.gutter)
                            .padding(.top, 16)
                            .padding(.bottom, 8)
                        }

                        let visible = snapshot.visibleApplications
                        if visible.isEmpty {
                            Text("이 상태의 신청이 없어요")
                                .dsTypography(DsType.body)
                                .foregroundStyle(DsColor.textSub)
                                .padding(.horizontal, DsSpace.gutter)
                                .padding(.vertical, 32)
                        } else {
                            ForEach(Array(visible.enumerated()), id: \.element.id) { index, application in
                                applicationCard(application, snapshot: snapshot)
                                    .padding(.horizontal, DsSpace.gutter)
                                    .padding(.top, index == 0 ? 8 : 12)
                            }
                        }
                    }
                    .padding(.bottom, 24)
                }
                .dsScrollEdgeEffect(.all)
            }
        }
    }

    private func filterPill(label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .dsTypography(selected ? DsType.captionBold : DsType.captionStrong)
                .foregroundStyle(selected ? DsColor.bg : DsColor.text)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(
                    selected ? DsColor.text : DsColor.surfaceRaised,
                    in: Capsule()
                )
                .overlay {
                    if !selected {
                        Capsule().strokeBorder(DsColor.line, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func cardSpec(for app: ActivityApplication, snapshot: ActivityState) -> ApplicationCardSpec {
        let period = app.periodLabel
        let openDetail = {
            if let numericId = Int64(app.id) {
                onOpenApplication?(numericId)
            }
        }

        switch app.status {
        case .reviewing:
            let badge: String
            let nextText: String
            switch app.negotiation {
            case .waitingApplicant:
                badge = "답변 필요"
                nextText = "제공자가 가격을 제안했어요"
            case .waitingProvider:
                badge = "협의 중"
                nextText = "제공자의 답변을 기다려요"
            case .offerRejected:
                badge = "제안 거절"
                nextText = "제안이 거절되어 다시 제안할 수 있어요"
            case .agreed:
                badge = "합의 완료"
                nextText = "가격 합의를 마쳤어요"
            case .none:
                badge = "신청 완료"
                nextText = "제공자와 금액 협의"
            }
            let suffix = app.awaitingMyAnswer ? "제안 도착" : "제안"
            return ApplicationCardSpec(
                badge: badge,
                badgeBackground: DsColor.pointTint,
                badgeForeground: DsColor.pointText,
                date: "\(CommonFormatters.shortDate(app.appliedAt)) 신청",
                subtitle: "\(period) · \(CommonFormatters.formatWon(app.proposedPrice)) \(suffix)",
                nextText: nextText,
                buttonLabel: app.awaitingMyAnswer ? "제안 확인하고 답하기" : "신청 상세 · 협의 보기",
                buttonStyle: app.awaitingMyAnswer ? .primary : .outline,
                onButton: openDetail
            )

        case .confirmed:
            return ApplicationCardSpec(
                badge: "예약 확정",
                badgeBackground: DsColor.surface,
                badgeForeground: DsColor.success,
                date: "\(CommonFormatters.shortDate(app.appliedAt)) 확정",
                subtitle: "\(period) · \(CommonFormatters.formatWon(app.finalPrice ?? app.proposedPrice)) 확정",
                nextText: "이용 안내 확인, 전후 사진 등록",
                buttonLabel: "이용 안내 · 전후 사진 등록",
                buttonStyle: .primary,
                onButton: openDetail
            )

        case .completed:
            let base = "\(period) · \(CommonFormatters.formatWon(app.finalPrice ?? app.proposedPrice))"
            let date = "\(CommonFormatters.md(app.completedAt ?? app.endDate)) 이용"
            let daysLeft = ReviewRules.reviewDaysLeft(
                status: app.status,
                completedAt: app.completedAt,
                endDate: app.endDate,
                today: snapshot.today
            ) ?? -1

            if snapshot.reviewOf(applicationId: app.id) != nil {
                return ApplicationCardSpec(
                    badge: "이용 완료",
                    badgeBackground: DsColor.surface,
                    badgeForeground: DsColor.toastSub,
                    date: date,
                    subtitle: base,
                    nextText: "후기를 남겼어요",
                    buttonLabel: "내 후기 보기",
                    buttonStyle: .outline,
                    onButton: { viewModel.selectTab(.reviews) }
                )
            } else if daysLeft >= 0 {
                return ApplicationCardSpec(
                    badge: "이용 완료",
                    badgeBackground: DsColor.surface,
                    badgeForeground: DsColor.toastSub,
                    date: date,
                    subtitle: base,
                    nextText: "후기 작성 · \(ReviewRules.formatDaysLeft(daysLeft))",
                    buttonLabel: "후기 쓰기",
                    buttonStyle: .primary,
                    onButton: {
                        path.append(.writeReview(applicationId: app.id, reviewId: nil, preloaded: nil))
                    }
                )
            } else {
                return ApplicationCardSpec(
                    badge: "이용 완료",
                    badgeBackground: DsColor.surface,
                    badgeForeground: DsColor.toastSub,
                    date: date,
                    subtitle: base,
                    nextText: "후기 작성 기한이 지났어요",
                    buttonLabel: "신청 상세 보기",
                    buttonStyle: .outline,
                    onButton: openDetail
                )
            }

        case .autoClosed:
            return ApplicationCardSpec(
                badge: "자동 취소",
                badgeBackground: DsColor.pointTint,
                badgeForeground: DsColor.danger,
                date: "\(CommonFormatters.shortDate(app.conflictAt ?? app.appliedAt)) 자동 취소",
                subtitle: "다른 신청이 겹치는 기간에 확정돼 자동 취소됐어요.",
                nextText: "남은 날짜 확인 후 다시 신청",
                buttonLabel: "다른 날짜로 다시 신청하기",
                buttonStyle: .outline,
                onButton: {
                    if let spaceId = Int64(app.spaceId) {
                        onOpenSpace?(spaceId)
                    }
                }
            )

        case .rejected:
            return ApplicationCardSpec(
                badge: "신청 거절",
                badgeBackground: DsColor.pointTint,
                badgeForeground: DsColor.danger,
                date: "\(CommonFormatters.shortDate(app.appliedAt)) 신청",
                subtitle: "\(period) · \(CommonFormatters.formatWon(app.proposedPrice)) 제안",
                nextText: "제공자가 신청을 승인하지 않았어요. 사유는 상세에서 확인해요",
                buttonLabel: "신청 상세 보기",
                buttonStyle: .outline,
                onButton: openDetail
            )

        case .canceled:
            return ApplicationCardSpec(
                badge: "취소됨",
                badgeBackground: DsColor.surface,
                badgeForeground: DsColor.textSub,
                date: "\(CommonFormatters.shortDate(app.appliedAt)) 신청",
                subtitle: period,
                nextText: "신청 상세 확인",
                buttonLabel: "신청 상세 보기",
                buttonStyle: .outline,
                onButton: openDetail
            )
        }
    }

    private func applicationCard(_ app: ActivityApplication, snapshot: ActivityState) -> some View {
        let spec = cardSpec(for: app, snapshot: snapshot)
        let closed = app.status == .autoClosed || app.status == .rejected
        let shape = RoundedRectangle(cornerRadius: DsRadius.card)
        let openDetail = {
            if let numericId = Int64(app.id) {
                onOpenApplication?(numericId)
            }
        }

        return VStack(alignment: .leading, spacing: 14) {
            Button(action: openDetail) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        ActivityStatusPill(spec.badge, background: spec.badgeBackground, color: spec.badgeForeground)
                        Spacer()
                        Text(spec.date)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                    }

                    HStack(spacing: 12) {
                        DsImage(url: app.thumbnailURL, cornerRadius: 12)
                            .frame(width: 64, height: 64)
                            .opacity(closed ? 0.45 : 1)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(app.spaceName)
                                .dsTypography(DsType.bodyBold)
                                .foregroundStyle(closed ? DsColor.textSub : DsColor.text)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Text(spec.subtitle)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("다음 할 일")
                            .dsTypography(DsType.captionBold)
                            .foregroundStyle(DsColor.textSub)
                        Text(spec.nextText)
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.text)
                            .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 12))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
            .accessibilityLabel("\(app.spaceName), 신청 상세 보기")

            if let secondaryLabel = spec.secondaryButtonLabel,
               let onSecondary = spec.onSecondaryButton {
                HStack(spacing: 8) {
                    ActivityCardButton(secondaryLabel, style: .outline, action: onSecondary)
                    ActivityCardButton(spec.buttonLabel, style: spec.buttonStyle, action: spec.onButton)
                }
            } else {
                ActivityCardButton(spec.buttonLabel, style: spec.buttonStyle, action: spec.onButton)
            }
        }
        .padding(16)
        .background(DsColor.bg, in: shape)
        .overlay {
            shape.strokeBorder(DsColor.line, lineWidth: 1)
        }
    }

    private var skeletonApplicationCard: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.card)
        return VStack(alignment: .leading, spacing: 14) {
            DsSkeleton(.line)
                .frame(width: 72, height: 24)
            HStack(spacing: 12) {
                DsSkeleton(.box)
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 8) {
                    DsSkeleton(.line)
                        .frame(height: 14)
                        .padding(.trailing, 64)
                    DsSkeleton(.line)
                        .frame(height: 12)
                        .padding(.trailing, 24)
                }
            }
            DsSkeleton(.box)
                .frame(height: 48)
        }
        .padding(16)
        .overlay {
            shape.strokeBorder(DsColor.line, lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }

    // MARK: - ACT-03 찜한 공간

    @ViewBuilder
    private var favoritesTab: some View {
        switch viewModel.favorites {
        case .pending:
            Color.clear
        case .skeleton:
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(0..<3, id: \.self) { _ in
                        skeletonFavoriteRow
                    }
                }
                .padding(DsSpace.gutter)
            }
        case .failed:
            DsErrorState(
                message: "연결 상태를 확인하고 다시 시도해 주세요.",
                title: "찜한 공간을 불러오지 못했어요",
                onRetry: { viewModel.retryFavorites() }
            )
            .padding(.horizontal, DsSpace.gutter)
        case .loaded(let spaces):
            if spaces.isEmpty {
                DsStatusBody(
                    icon: .heart,
                    tint: DsColor.point,
                    background: DsColor.pointTint,
                    title: "찜한 공간이 없어요",
                    message: "마음에 드는 공간의 하트를 누르면\n여기에 모아 볼 수 있어요."
                ) {
                    DsButton("공간 둘러보기", style: .secondary, action: onBrowseSpaces)
                        .frame(width: 200)
                }
                .padding(.horizontal, DsSpace.gutter)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text("찜한 공간 \(spaces.count)곳 · 최근 찜한 순")
                                .dsTypography(DsType.bodyStrong)
                                .foregroundStyle(DsColor.text)
                            Spacer()
                            Button {
                                viewModel.toggleEditFavorites()
                            } label: {
                                Text(viewModel.editingFavorites ? "완료" : "편집")
                                    .dsTypography(DsType.label)
                                    .foregroundStyle(DsColor.textSub)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 48)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
                        }

                        ForEach(spaces) { space in
                            favoriteRow(space)
                        }

                        if viewModel.editingFavorites {
                            let selectedCount = viewModel.selectedFavorites.count
                            DsButton(
                                selectedCount > 0 ? "선택한 \(selectedCount)곳 찜 해제" : "해제할 공간을 골라 주세요",
                                style: .secondary,
                                enabled: selectedCount > 0
                            ) {
                                viewModel.removeSelectedFavorites()
                            }
                        } else if let similar = viewModel.similar {
                            similarCard(similar)
                        }
                    }
                    .padding(DsSpace.gutter)
                }
                .dsScrollEdgeEffect(.all)
            }
        }
    }

    private func favoriteRow(_ space: ActivityFavoriteSpace) -> some View {
        let isEditing = viewModel.editingFavorites
        let isSelected = viewModel.selectedFavorites.contains(space.id)

        return HStack(spacing: 12) {
            Button {
                if isEditing {
                    viewModel.toggleFavoriteSelection(spaceId: space.id)
                } else if !space.paused {
                    onOpenSpace?(space.spaceId)
                }
            } label: {
                HStack(spacing: 12) {
                    DsImage(url: space.thumbnailURL, cornerRadius: DsRadius.sm)
                        .frame(width: 96, height: 96)
                        .opacity(space.paused ? 0.5 : 1)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(space.name)
                            .dsTypography(DsType.heading)
                            .foregroundStyle(space.paused ? DsColor.textSub : DsColor.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        if space.paused {
                            Text("제공자가 공개를 잠시 멈췄어요")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                            DsBadge("지금은 비공개예요", color: DsColor.textSub)
                        } else {
                            Text("\(space.regionLabel) · \(space.areaSqm)㎡ · 최대 \(space.capacity)명")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                            if let price = space.pricePerDay {
                                HStack(alignment: .firstTextBaseline, spacing: 4) {
                                    Text(CommonFormatters.formatWon(price))
                                        .dsTypography(DsType.price)
                                        .foregroundStyle(DsColor.text)
                                    Text("/ \(space.priceUnit)")
                                        .dsTypography(DsType.caption)
                                        .foregroundStyle(DsColor.textSub)
                                }
                            } else {
                                Text("가격 문의")
                                    .dsTypography(DsType.price)
                                    .foregroundStyle(DsColor.textSub)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(RoundedRectangle(cornerRadius: DsRadius.sm))
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
            .disabled(!isEditing && space.paused)

            if isEditing {
                DsCheckbox(checked: isSelected) { _ in
                    viewModel.toggleFavoriteSelection(spaceId: space.id)
                }
            } else {
                DsIconButton(.heartFill, accessibilityLabel: "찜 해제", tint: DsColor.point, iconSize: 22) {
                    viewModel.unfavorite(spaceId: space.id)
                }
            }
        }
    }

    private func similarCard(_ suggestion: ActivitySimilarSuggestion) -> some View {
        Button {
            openSimilarSpaces(suggestion)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("찜한 공간과 비슷한 곳")
                        .dsTypography(DsType.heading)
                        .foregroundStyle(DsColor.text)
                    Text("\(suggestion.regionLabels.joined(separator: "·"))에서 \(suggestion.activityLabel)에 맞는 빈 상가 \(suggestion.count)곳이 더 있어요.")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                DsIcon(.chevronRight, size: 20, color: DsColor.text)
            }
            .padding(16)
            .background(DsColor.pointTint, in: RoundedRectangle(cornerRadius: DsRadius.card))
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.card))
    }

    private func openSimilarSpaces(_ suggestion: ActivitySimilarSuggestion) {
        let regions = suggestion.regionCodes.compactMap(ExploreRegion.init(rawValue:))
        guard let appState, let activity = ExploreActivity(rawValue: suggestion.activityCode) else {
            onBrowseSpaces()
            return
        }
        appState.pendingSimilarSeed = ExploreSimilarSeed(regions: regions, activity: activity)
        appState.creatorTab = .home
        appState.homePath = [.list]
    }

    private var skeletonFavoriteRow: some View {
        HStack(spacing: 12) {
            DsSkeleton(.box)
                .frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 8) {
                DsSkeleton(.line)
                    .frame(height: 14)
                    .padding(.trailing, 56)
                DsSkeleton(.line)
                    .frame(height: 12)
                    .padding(.trailing, 96)
                DsSkeleton(.line)
                    .frame(width: 100, height: 14)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }

    // MARK: - ACT-04 내 후기

    @ViewBuilder
    private var reviewsTab: some View {
        let snapshot = viewModel.state
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if !viewModel.reviewsFailed {
                    Text("작성한 후기 \(viewModel.reviews.count)개")
                        .dsTypography(DsType.bodyStrong)
                        .foregroundStyle(DsColor.text)
                }

                if viewModel.reviewsFailed {
                    DsErrorState(
                        message: "네트워크를 확인하고 다시 시도해 주세요.",
                        title: "후기를 불러오지 못했어요",
                        onRetry: { viewModel.retryReviews() }
                    )
                }

                ForEach(viewModel.reviews) { review in
                    reviewCard(review)
                }

                if case .loaded = viewModel.applications {
                    let writable = snapshot.writable
                    if writable.isEmpty {
                        DsInfoBox {
                            Text("지금 쓸 수 있는 후기가 없어요")
                                .dsTypography(DsType.bodyStrong)
                                .foregroundStyle(DsColor.text)
                            Text("이용을 마치면 여기에서 바로 후기를 쓸 수 있어요. 후기는 이용 완료 후 14일 안에 쓸 수 있어요.")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                    } else {
                        ForEach(writable) { app in
                            let daysLeft = ReviewRules.reviewDaysLeft(
                                status: app.status,
                                completedAt: app.completedAt,
                                endDate: app.endDate,
                                today: snapshot.today
                            ) ?? 0
                            writableCard(app, daysLeft: daysLeft)
                        }
                    }
                }
            }
            .padding(DsSpace.gutter)
        }
        .dsScrollEdgeEffect(.all)
    }

    private func reviewCard(_ review: ActivityMyReview) -> some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.card)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(review.spaceName)
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(CommonFormatters.ymd(review.writtenAt))
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }

            Text("\(review.activity) · \(CommonFormatters.ymd(review.usedAt)) · \(review.usedDays)일 이용")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)

            ActivityStarRow(rating: review.rating)

            Text(review.text)
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.text)

            HStack(spacing: 8) {
                ActivityCardButton(
                    "수정",
                    style: .outline,
                    textStyle: DsType.heading,
                    cornerRadius: DsRadius.sm
                ) {
                    path.append(
                        .writeReview(
                            applicationId: review.applicationId,
                            reviewId: review.id,
                            preloaded: review
                        )
                    )
                }

                ActivityCardButton(
                    "삭제",
                    style: .outline,
                    textStyle: DsType.heading,
                    textColor: DsColor.danger,
                    cornerRadius: DsRadius.sm
                ) {
                    viewModel.requestDelete(review)
                }
            }
        }
        .padding(16)
        .background(DsColor.surfaceRaised, in: shape)
        .overlay {
            shape.strokeBorder(DsColor.line, lineWidth: 1)
        }
    }

    private func writableCard(_ app: ActivityApplication, daysLeft: Int) -> some View {
        Button {
            path.append(.writeReview(applicationId: app.id, reviewId: nil, preloaded: nil))
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(app.spaceName) 후기를 쓸 수 있어요")
                        .dsTypography(DsType.bodyStrong)
                        .foregroundStyle(DsColor.text)
                        .multilineTextAlignment(.leading)
                    Text("\(app.periodLabel) 이용 · 후기 작성 \(ReviewRules.formatDaysLeft(daysLeft))")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                DsIcon(.chevronRight, size: 20, color: DsColor.text)
            }
            .padding(16)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.card))
        .accessibilityLabel("\(app.spaceName) 후기 쓰기")
    }

    @ViewBuilder
    private func destinationView(for route: ActivityRoute) -> some View {
        switch route {
        case .writeReview(let applicationId, let reviewId, let preloaded):
            WriteReviewView(
                applicationId: applicationId,
                reviewId: reviewId,
                preloadedReview: preloaded,
                service: service,
                onBack: {
                    if !path.isEmpty { path.removeLast() }
                },
                onSpaceReviews: { spaceId in
                    path.removeAll()
                    if let numericId = Int64(spaceId), let onOpenSpace {
                        onOpenSpace(numericId)
                    } else {
                        viewModel.selectTab(.reviews)
                    }
                },
                onApplications: {
                    path.removeAll()
                    viewModel.selectTab(.applications)
                }
            )
        case .photoRecord(let applicationId, let spaceName, let period):
            PhotoRecordView(
                applicationId: applicationId,
                spaceName: spaceName,
                period: period,
                onBack: {
                    if !path.isEmpty { path.removeLast() }
                },
                onApplicationDetail: {
                    if let numericId = Int64(applicationId) {
                        onOpenApplication?(numericId)
                    }
                }
            )
        }
    }
}
