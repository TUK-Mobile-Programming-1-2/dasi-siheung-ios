import SwiftUI

enum ExploreDone: String, Identifiable {
    case agreement = "합의 금액을 반영했어요"
    case application = "신청을 취소했어요"
    case reservation = "예약을 취소했어요"
    var id: Self { self }
}

struct ExploreDoneView: View {
    let kind: ExploreDone
    let summary: String
    var backToChat: (() -> Void)?
    let finish: () -> Void

    private var topTitle: String {
        switch kind {
        case .agreement: return "가격 협의"
        case .application, .reservation: return "취소 완료"
        }
    }

    private var message: String {
        switch kind {
        case .agreement:
            let amountText = summary.trimmed.isEmpty ? "합의한 금액" : summary
            return "\(amountText)으로\n신청서를 고쳤어요. 제공자가 승인하면 확정돼요."
        case .application:
            return "제공자에게 취소 알림을 보냈어요.\n마음이 바뀌면 같은 공간에 다시 신청할 수 있어요."
        case .reservation:
            return "무료 취소로 처리했어요.\n해당 날짜는 다시 예약할 수 있게 열렸어요."
        }
    }

    var body: some View {
        NavigationStack {
            DsStatusScreen(
                topTitle: topTitle,
                icon: .check,
                tone: .positive,
                title: kind.rawValue,
                message: message,
                primaryLabel: kind == .agreement ? "신청 상세 보기" : "내 신청 내역으로",
                onPrimary: finish,
                onBack: backToChat ?? finish,
                secondaryLabel: backToChat != nil ? "대화로 돌아가기" : nil,
                onSecondary: backToChat ?? {}
            )
        }
        .tint(DsColor.text)
    }
}

enum OfferAction: String, Identifiable {
    case accept = "제안 수락"
    case counter = "다시 제안"
    case reject = "제안 거절"
    case cancel = "취소하기"
    var id: Self { self }
}

struct CreatorApplicationDetail: View {
    @Environment(ExploreState.self) private var state
    let id: Int64

    var body: some View {
        RemoteExploreContent(load: { try await state.api.send(Endpoints.application(id: id)) }) {
            ApplicationStatusBody(application: $0)
        }
        .navigationTitle("신청 상세")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

private struct ApplicationStatusBody: View {
    @Environment(ExploreState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State var application: ApplicationDTO
    @State private var action: OfferAction?
    @State private var showNeedsNegotiation = false
    @State private var done: ExploreDone?
    @State private var sending = false
    @State private var amount = ""
    @State private var note = ""
    @State private var error: String?

    private var stage: ApplicationStage { application.stage() }

    private var dateLabel: String {
        if let start = ExploreDate.parse(application.startDate),
           let end = ExploreDate.parse(application.endDate) {
            return RentalPeriod(start: start, end: end).applyLabel
        }
        return "\(application.startDate) ~ \(application.endDate)"
    }

    private var shortDateLabel: String {
        if let start = ExploreDate.parse(application.startDate),
           let end = ExploreDate.parse(application.endDate) {
            return RentalPeriod(start: start, end: end).short
        }
        return "\(application.startDate) ~ \(application.endDate)"
    }

    private var spaceTitle: String {
        application.space?.title ?? "공간"
    }

    private var spaceThumbURL: URL? {
        ExploreFormat.media(application.space?.thumbnailUrl)
    }

    private var activitySummary: String {
        let activityLabel = application.activityType.flatMap(ExploreActivity.init(rawValue:))?.label
        return [
            activityLabel,
            "\(application.headcount)명",
            application.activityTitle.trimmed.isEmpty ? nil : application.activityTitle,
        ]
        .compactMap { $0 }
        .joined(separator: " · ")
    }

    private var appliedMetaText: String {
        let appliedDate = CommonFormatters.dotDate(application.createdAt)
        if appliedDate.isEmpty {
            return "신청 번호 \(application.id)"
        }
        return "\(appliedDate) 신청 · 신청 번호 \(application.id)"
    }

    var body: some View {
        ZStack {
            stageScreen

            if let active = action, active != .counter {
                dialogOverlay(for: active)
            } else if showNeedsNegotiation {
                DsDialog(
                    title: "제공자와 협의가 필요해요",
                    message: "이용일 3일 전이 지나서 바로 취소할 수 없어요. 대화로 취소 조건을 맞춰 주세요.",
                    confirmLabel: "제공자와 대화",
                    dismissLabel: "닫기",
                    onConfirm: {
                        showNeedsNegotiation = false
                        openChat()
                    },
                    onDismiss: { showNeedsNegotiation = false }
                )
            }

            DsSubmittingOverlay(visible: sending)
        }
        .sheet(
            isPresented: Binding(
                get: { action == .counter },
                set: { isPresented in if !isPresented && action == .counter { action = nil } }
            )
        ) {
            counterOfferSheet
        }
        .fullScreenCover(item: $done) { kind in
            ExploreDoneView(kind: kind, summary: ExploreFormat.won(application.totalPrice)) {
                done = nil
                if kind != .agreement {
                    state.pop()
                    state.router.creatorTab = .activity
                }
            }
        }
        .task {
            // Refresh decisions after returning from the conversation.
            do {
                let fresh = try await state.api.send(Endpoints.application(id: application.id))
                try Task.checkCancellation()
                application = fresh
            } catch { if !Task.isCancelled { state.show(error.localizedDescription, tone: .error) } }
        }
    }

    @ViewBuilder
    private var stageScreen: some View {
        switch stage {
        case .reviewing: reviewingScreen
        case .confirmed: confirmedScreen
        case .rejected: rejectedScreen
        case .completed: completedScreen
        case .autoClosed: autoClosedScreen
        case .canceled: canceledScreen
        }
    }

    // MARK: - Reviewing

    private var reviewingBadgeText: String {
        if application.awaitingMyAnswer { return "가격 제안 도착 · 답변 필요" }
        switch application.negotiationStatus {
        case "WAITING_PROVIDER": return "제안 전달 · 제공자 답변 대기"
        case "OFFER_REJECTED": return "가격 제안 거절 · 재제안 가능"
        case "AGREED": return "가격 합의 완료 · 승인 대기"
        default: return "신청 완료 · 검토 중"
        }
    }

    private var reviewingTitle: String {
        if application.awaitingMyAnswer { return "제공자가 가격을\n제안했어요" }
        switch application.negotiationStatus {
        case "WAITING_PROVIDER": return "제공자의 답변을\n기다리고 있어요"
        case "OFFER_REJECTED": return "가격 제안이 거절되어\n다시 협의할 수 있어요"
        case "AGREED": return "합의한 금액으로\n승인을 기다리고 있어요"
        default: return "제공자가 신청서를\n검토하고 있어요"
        }
    }

    private var reviewingPriceLabel: String {
        if application.awaitingMyAnswer { return "제공자 제안가" }
        switch application.negotiationStatus {
        case "OFFER_REJECTED": return "현재 신청 금액"
        case "AGREED": return "합의 금액"
        default: return "희망 제안가"
        }
    }

    private var reviewingScreen: some View {
        DsSubScreen(
            title: "신청 상세",
            bottomBar: {
                if application.awaitingMyAnswer {
                    DsButton("제안 수락하기") { select(.accept) }
                    if application.canCounterOffer {
                        DsButton("다시 제안하기", style: .secondary) { select(.counter) }
                    }
                    HStack(spacing: 8) {
                        textLinkButton("제안 거절하기", color: DsColor.danger) { select(.reject) }
                            .frame(maxWidth: .infinity)
                        textLinkButton("채팅으로 협의하기", color: DsColor.pointText) { openChat() }
                            .frame(maxWidth: .infinity)
                    }
                } else if application.canCounterOffer {
                    DsButton("다시 제안하기") { select(.counter) }
                    DsButton("채팅으로 가격 협의", style: .secondary) { openChat() }
                } else {
                    Button(action: openChat) {
                        HStack(spacing: 6) {
                            DsIcon(.chat, size: 18, color: DsColor.onPoint)
                            Text("채팅으로 가격 협의")
                                .dsTypography(DsType.bodyBold)
                                .foregroundStyle(DsColor.onPoint)
                        }
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(DsColor.point, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                    }
                    .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
                }
                textLinkButton("신청 취소하기", color: DsColor.textSub) { select(.cancel) }
            }
        ) {
            Spacer().frame(height: 8)
            ExploreStatusBadge(reviewingBadgeText, tone: .point)
            Spacer().frame(height: 10)
            Text(reviewingTitle)
                .dsTypography(DsType.display)
                .foregroundStyle(DsColor.text)
                .accessibilityAddTraits(.isHeader)
            Spacer().frame(height: 10)
            Text(appliedMetaText)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Spacer().frame(height: 24)

            ApplicationProgressSteps(current: 1)
            Spacer().frame(height: 24)

            summaryCard(outlined: true) {
                spaceSummaryHeader
                DsDivider()
                DsKeyValueRow(label: "희망 기간", value: dateLabel)
                let price = application.awaitingMyAnswer
                    ? (application.pendingOfferAmount ?? application.totalPrice)
                    : application.totalPrice
                DsKeyValueRow(label: reviewingPriceLabel, value: ExploreFormat.price(price), strong: true)
                if !application.plan.trimmed.isEmpty {
                    DsDivider()
                    Text("활동 계획")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                    Text(application.plan)
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.text)
                }
            }

            if !application.offers.isEmpty {
                Spacer().frame(height: 20)
                Text("가격 제안 내역")
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer().frame(height: 10)
                DsOfferHistory(offerRows)
            }

            Spacer().frame(height: 12)
            DsInfoNote("전후 사진 등록은 승인 후, 후기 작성은 이용이 끝나면 열려요.")
            Spacer().frame(height: 24)
        }
    }

    // MARK: - Confirmed

    private var confirmedScreen: some View {
        DsSubScreen(
            title: "신청 상세",
            bottomBar: {
                Button {
                    if !application.allowsReservationCancellation() {
                        showNeedsNegotiation = true
                    } else {
                        select(.cancel)
                    }
                } label: {
                    Text("예약 취소하기")
                        .dsTypography(DsType.heading)
                        .foregroundStyle(DsColor.danger)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .contentShape(Rectangle())
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
            }
        ) {
            statusHeader(
                badge: "예약 확정",
                tone: .neutral,
                title: "예약이 확정됐어요",
                message: "제공자가 신청을 승인했어요. 확정 일정과 이용 안내를 확인해 주세요."
            )
            ApplicationProgressSteps(current: 2)
            Spacer().frame(height: 20)

            summaryCard {
                spaceSummaryHeader
                DsDivider()
                if !application.activityTitle.trimmed.isEmpty {
                    DsKeyValueRow(label: "활동 목적", value: application.activityTitle)
                }
                DsKeyValueRow(label: "확정 일정", value: dateLabel)
                DsKeyValueRow(label: "동시 이용 인원", value: "\(application.headcount)명")
                DsKeyValueRow(label: "최종 합의 금액", value: ExploreFormat.price(application.totalPrice), strong: true)
            }

            Spacer().frame(height: 16)
            actionRow(
                icon: .camera,
                title: "전후 사진 기록",
                subtitle: "이용 전 사진을 올려 주세요"
            ) {
                state.push(.photoRecord(
                    applicationID: String(application.id),
                    spaceName: spaceTitle,
                    period: shortDateLabel
                ))
            }
            actionRow(icon: .chat, title: "제공자와 대화", action: openChat)
            actionRow(icon: .check, title: "이용 완료 상태 보기") {
                state.router.creatorTab = .activity
            }
            Spacer().frame(height: 16)
            DsInfoNote("이용일 3일 전까지는 무료로 취소할 수 있어요.")
            Spacer().frame(height: 24)
        }
    }

    // MARK: - Rejected

    private var rejectedScreen: some View {
        DsSubScreen(
            title: "신청 상세",
            bottomBar: {
                DsButton("다른 공간 찾기") { state.push(.list) }
                if let space = application.space {
                    DsButton("다른 날짜로 신청", style: .ghost) {
                        state.push(.spaceDetail(space.id))
                        state.push(.apply(space.id))
                    }
                }
            }
        ) {
            statusHeader(
                badge: "승인되지 않음",
                tone: .danger,
                title: "신청이 승인되지 않았어요",
                message: nil
            )

            VStack(alignment: .leading, spacing: 6) {
                Text("제공자가 남긴 사유")
                    .dsTypography(DsType.captionStrong)
                    .foregroundStyle(DsColor.textSub)
                Text(
                    application.statusReason?.trimmed.isEmpty == false
                        ? application.statusReason!
                        : "제공자가 사유를 남기지 않았어요."
                )
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))

            Spacer().frame(height: 16)
            summaryCard(outlined: true) {
                spaceSummaryHeader
                DsDivider()
                DsKeyValueRow(label: "신청 기간", value: shortDateLabel)
                DsKeyValueRow(label: "동시 이용 인원", value: "\(application.headcount)명")
                DsKeyValueRow(label: "신청 금액", value: ExploreFormat.price(application.totalPrice))
            }
            Spacer().frame(height: 24)
        }
    }

    // MARK: - Completed

    private var completedScreen: some View {
        DsSubScreen(
            title: "신청 상세",
            bottomBar: {
                DsButton("후기 쓰기") {
                    state.push(.writeReview(applicationID: String(application.id)))
                }
            }
        ) {
            statusHeader(
                badge: "이용 완료",
                tone: .neutral,
                title: "공간 이용을 마쳤어요",
                message: "다음 창작자를 위해 후기를 남겨 주세요. 14일 안에 쓸 수 있어요."
            )
            ApplicationProgressSteps(current: 3)
            Spacer().frame(height: 20)

            summaryCard {
                spaceSummaryHeader
                DsDivider()
                DsKeyValueRow(label: "이용 기간", value: dateLabel)
                DsKeyValueRow(label: "동시 이용 인원", value: "\(application.headcount)명")
                DsKeyValueRow(label: "결제 금액", value: ExploreFormat.price(application.totalPrice), strong: true)
            }

            Spacer().frame(height: 16)
            actionRow(icon: .camera, title: "전후 사진 확인") {
                state.push(.photoRecord(
                    applicationID: String(application.id),
                    spaceName: spaceTitle,
                    period: shortDateLabel
                ))
            }
            actionRow(icon: .chat, title: "제공자와 대화", action: openChat)
            actionRow(icon: .check, title: "신청 내역 보기") {
                state.router.creatorTab = .activity
            }
            Spacer().frame(height: 24)
        }
    }

    // MARK: - AutoClosed

    private var autoClosedScreen: some View {
        let appliedDate = CommonFormatters.dotDate(application.createdAt)
        let decidedDate = CommonFormatters.dotDate(application.decidedAt)
        let conflictCaption = [decidedDate.isEmpty ? nil : decidedDate, "같은 기간 겹침"]
            .compactMap { $0 }
            .joined(separator: " · ")

        return DsSubScreen(
            title: "신청 상세",
            bottomBar: {
                if let space = application.space {
                    DsButton("다른 날짜로 신청") {
                        state.push(.spaceDetail(space.id))
                        state.push(.apply(space.id))
                    }
                }
                DsButton("다른 공간 찾기", style: .ghost) { state.push(.list) }
            }
        ) {
            statusHeader(
                badge: "자동 취소",
                tone: .danger,
                title: "다른 신청이 먼저 확정됐어요",
                message: application.statusReason?.trimmed.isEmpty == false
                    ? application.statusReason!
                    : "겹치는 기간에 다른 신청이 승인돼 이 신청은 자동으로 취소됐어요."
            )

            summaryCard {
                DsKeyValueRow(label: "신청 번호", value: "\(application.id)")
                DsKeyValueRow(label: "공간", value: spaceTitle)
                DsKeyValueRow(label: "희망 기간", value: shortDateLabel)
            }

            Spacer().frame(height: 16)
            timelineStep(title: "신청 완료", caption: appliedDate, done: true, last: false)
            timelineStep(title: "다른 신청이 예약 확정됨", caption: conflictCaption, done: true, last: false)
            timelineStep(title: "자동 취소", caption: "다른 날짜로 다시 신청할 수 있어요", done: false, last: true)
            Spacer().frame(height: 24)
        }
    }

    // MARK: - Canceled

    private var canceledScreen: some View {
        DsSubScreen(
            title: "신청 상세",
            bottomBar: {
                DsButton("다른 공간 찾기") { state.push(.list) }
            }
        ) {
            statusHeader(
                badge: "취소됨",
                tone: .neutral,
                title: "취소한 신청이에요",
                message: "같은 공간에 다시 신청하려면 신청서를 처음부터 작성해 주세요."
            )
            summaryCard {
                DsKeyValueRow(label: "신청 번호", value: "\(application.id)")
                DsKeyValueRow(label: "공간", value: spaceTitle)
                DsKeyValueRow(label: "희망 기간", value: shortDateLabel)
            }
            Spacer().frame(height: 24)
        }
    }

    // MARK: - Dialogs & Counter Sheet

    @ViewBuilder
    private func dialogOverlay(for active: OfferAction) -> some View {
        switch active {
        case .accept:
            DsDialog(
                title: "제안을 수락할까요?",
                message: "제공자가 보낸 \(ExploreFormat.won(application.pendingOfferAmount ?? application.totalPrice))(\(application.days)일 전체)이 합의 금액이 돼요.",
                confirmLabel: "수락",
                dismissLabel: "닫기",
                onConfirm: {
                    action = nil
                    sending = true
                    Task { await perform(.accept) }
                },
                onDismiss: { action = nil }
            )
        case .reject:
            DsDialog(
                title: "가격 제안을 거절할까요?",
                message: "제안 금액(\(ExploreFormat.won(application.pendingOfferAmount ?? application.totalPrice)))은 반영되지 않고 신청은 검토 중으로 남아요. 다시 가격을 제안할 수 있어요.",
                confirmLabel: "제안 거절",
                dismissLabel: "닫기",
                destructive: true,
                onConfirm: {
                    action = nil
                    sending = true
                    Task { await perform(.reject) }
                },
                onDismiss: {
                    note = ""
                    action = nil
                }
            ) {
                DsInputField(
                    text: $note.limited(300),
                    label: "거절 사유 (선택)",
                    placeholder: "예: 예산 범위와 조금 차이가 있어요",
                    helper: "\(note.trimmed.utf16.count) / 300",
                    singleLine: false,
                    minHeight: 76
                )
            }
        case .cancel:
            let isConfirmed = stage == .confirmed
            DsDialog(
                title: isConfirmed ? "예약을 취소할까요?" : "신청을 취소할까요?",
                message: isConfirmed
                    ? "이용일 3일 전까지는 무료로 취소돼요. 지금 취소하면 무료예요."
                    : "취소하면 되돌릴 수 없어요. 같은 날짜에 다시 신청하려면 신청서를 처음부터 작성해야 해요.",
                confirmLabel: isConfirmed ? "예약 취소" : "신청 취소",
                dismissLabel: "닫기",
                destructive: true,
                onConfirm: {
                    action = nil
                    sending = true
                    Task { await perform(.cancel) }
                },
                onDismiss: { action = nil }
            )
        case .counter:
            EmptyView()
        }
    }

    private var counterOfferSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    let formattedAmount = DsWonFormatter.format(amount)
                    DsInputField(
                        text: $amount.limited(9, digits: true),
                        label: "제안 금액 (\(application.days)일 전체)",
                        placeholder: "금액을 적어 주세요",
                        helper: formattedAmount.isEmpty ? nil : formattedAmount,
                        keyboardType: .numberPad
                    )
                    DsInputField(
                        text: $note.limited(300),
                        label: "제안 내용 (선택)",
                        placeholder: "예: 빔 프로젝터 무료 사용, 퇴실 시 원상복구 사진",
                        helper: "\(note.trimmed.utf16.count) / 300",
                        singleLine: false,
                        minHeight: 88
                    )
                    DsKeyValueRow(label: "이용 기간", value: dateLabel)
                    Text("지금 신청 금액 또는 제안가에 맞춰 새 제안을 보낼 수 있어요.")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                    if let error {
                        Text(error)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.danger)
                    }
                    DsPrimaryButton(
                        "제안 보내기",
                        enabled: (Int(amount) ?? 0) > 0,
                        loading: sending
                    ) {
                        sending = true
                        Task { await perform(.counter) }
                    }
                }
                .padding(DsSpace.gutter)
            }
            .background(DsColor.bg.ignoresSafeArea())
            .disabled(sending)
            .navigationTitle("다시 제안")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { action = nil }
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                        .disabled(sending)
                }
            }
        }
        .tint(DsColor.text)
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(sending)
    }

    // MARK: - Subcomponents

    private func statusHeader(
        badge: String,
        tone: ExploreStatusBadgeTone,
        title: String,
        message: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 16)
            ExploreStatusBadge(badge, tone: tone)
            Spacer().frame(height: 16)
            Text(title)
                .dsTypography(DsType.display)
                .foregroundStyle(DsColor.text)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Spacer().frame(height: 8)
                Text(message)
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
            }
            Spacer().frame(height: 16)
        }
    }

    private func summaryCard<Content: View>(
        outlined: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.card)
        return VStack(alignment: .leading, spacing: 14) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(outlined ? DsColor.bg : DsColor.surface, in: shape)
        .overlay {
            if outlined {
                shape.strokeBorder(DsColor.line, lineWidth: 1)
            }
        }
    }

    private var spaceSummaryHeader: some View {
        Group {
            if let space = application.space {
                Button {
                    state.push(.spaceDetail(space.id))
                } label: {
                    spaceHeaderContent(showChevron: true)
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
            } else {
                spaceHeaderContent(showChevron: false)
            }
        }
    }

    private func spaceHeaderContent(showChevron: Bool) -> some View {
        HStack(spacing: 12) {
            DsImage(url: spaceThumbURL, cornerRadius: 12)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(spaceTitle)
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !activitySummary.isEmpty {
                    Text(activitySummary)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showChevron {
                DsIcon(.chevronRight, size: 16, color: DsColor.textSub)
            }
        }
    }

    private func actionRow(
        icon: DsIconName,
        title: String,
        subtitle: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: DsRadius.sm)
                            .fill(DsColor.surface)
                            .frame(width: 40, height: 40)
                        DsIcon(icon, size: 20, color: DsColor.text)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .dsTypography(DsType.bodyStrong)
                            .foregroundStyle(DsColor.text)
                        if let subtitle {
                            Text(subtitle)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    DsIcon(.chevronRight, size: 20, color: DsColor.textSub)
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
            DsDivider()
        }
    }

    private func timelineStep(title: String, caption: String, done: Bool, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(done ? DsColor.point : DsColor.danger)
                        .frame(width: 20, height: 20)
                    DsIcon(
                        done ? .check : .close,
                        size: 12,
                        color: done ? DsColor.onPoint : DsColor.onDanger
                    )
                }
                if !last {
                    Rectangle()
                        .fill(DsColor.point)
                        .frame(width: 2)
                        .frame(minHeight: 28, maxHeight: .infinity)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .dsTypography(DsType.bodyStrong)
                    .foregroundStyle(done ? DsColor.text : DsColor.danger)
                if !caption.isEmpty {
                    Text(caption)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            }
        .padding(.bottom, last ? 0 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private func textLinkButton(_ label: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .dsTypography(DsType.captionStrong)
                .foregroundStyle(color)
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
    }

    private var offerRows: [DsOfferRow] {
        application.offers.map { offer in
            let fromMe = offer.proposerSide == "APPLICANT"
            let who = fromMe ? "내 제안" : (offer.proposerName.trimmed.isEmpty ? "제공자" : offer.proposerName)
            let timestamp = CommonFormatters.parseDateTime(offer.createdAt)
                .map { ExploreDate.format($0, "MM.dd HH:mm") } ?? ""
            return DsOfferRow(
                fromMe: fromMe,
                who: who,
                amount: ExploreFormat.won(offer.amount),
                message: offer.message ?? "",
                at: timestamp,
                accepted: offer.acceptedAt != nil,
                rejected: offer.rejectedAt != nil,
                rejectionMessage: offer.rejectionMessage ?? ""
            )
        }
    }

    // MARK: - Actions

    private func openChat() {
        state.push(
            .chat(
                application.conversationId.map(ExploreChatReference.conversation)
                    ?? .application(application.id)
            )
        )
    }

    private func select(_ selected: OfferAction) {
        if selected == .counter, let seed = application.pendingOfferAmount ?? (application.totalPrice > 0 ? application.totalPrice : nil) {
            amount = String(seed)
        } else {
            amount = ""
        }
        note = ""
        error = nil
        action = selected
    }

    private func perform(_ selected: OfferAction) async {
        defer { sending = false }
        let id = application.id
        do {
            var result: ExploreDone?
            switch selected {
            case .accept:
                application = try await state.api.send(Endpoints.acceptOffer(id: id))
            case .counter:
                guard let value = Int(amount), value > 0 else { return }
                application = try await state.api.send(
                    Endpoints.offer(
                        id: id,
                        body: PriceOfferRequest(amount: value, message: note.trimmed.isEmpty ? nil : note.trimmed)))
            case .reject:
                application = try await state.api.send(
                    Endpoints.rejectOffer(
                        id: id, body: RejectOfferRequest(message: note.trimmed.isEmpty ? nil : note.trimmed)))
            case .cancel:
                if stage == .confirmed && !application.allowsReservationCancellation() {
                    showNeedsNegotiation = true
                    return
                }
                result = stage == .confirmed ? .reservation : .application
                application = try await state.cancel(application)
            }
            action = nil
            if let result {
                done = result
            } else {
                let message: String = switch selected {
                case .accept: "제안을 수락했어요. 합의한 금액으로 진행돼요."
                case .counter: "가격을 제안했어요"
                case .reject: "제안을 거절했어요"
                case .cancel: ""
                }
                if !message.isEmpty { state.show(message) }
            }
        } catch {
            self.error = error.localizedDescription
            if selected == .counter {
                // Error shows inline inside the counter sheet.
            } else if selected != .cancel {
                state.show(error.localizedDescription, tone: .error)
            }
        }
    }
}

private struct ApplicationProgressSteps: View {
    let current: Int
    private let labels = ["신청", "검토·협의", "예약 확정", "이용 완료"]

    var body: some View {
        let safeCurrent = min(max(0, current), labels.count - 1)
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                if index > 0 {
                    Rectangle()
                        .fill(index <= safeCurrent ? DsColor.point : DsColor.line)
                        .frame(maxWidth: .infinity)
                        .frame(height: 2)
                        .padding(.top, 13)
                }
                VStack(spacing: 6) {
                    stepCircle(index: index, current: safeCurrent)
                    Text(label)
                        .dsTypography(index <= safeCurrent ? DsType.captionBold : DsType.captionStrong)
                        .foregroundStyle(index <= safeCurrent ? DsColor.text : DsColor.textSub)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .frame(width: 60)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("진행 단계 \(labels.count)단계 중 \(safeCurrent + 1)단계, \(labels[safeCurrent])")
    }

    @ViewBuilder
    private func stepCircle(index: Int, current: Int) -> some View {
        if index < current {
            ZStack {
                Circle()
                    .fill(DsColor.point)
                    .frame(width: 28, height: 28)
                DsIcon(.check, size: 16, color: DsColor.onPoint)
            }
        } else if index == current {
            ZStack {
                Circle()
                    .strokeBorder(DsColor.point, lineWidth: 2)
                    .frame(width: 28, height: 28)
                Circle()
                    .fill(DsColor.point)
                    .frame(width: 10, height: 10)
            }
        } else {
            ZStack {
                Circle()
                    .fill(DsColor.surface)
                    .frame(width: 28, height: 28)
                Circle()
                    .fill(DsColor.lineStrong)
                    .frame(width: 8, height: 8)
            }
        }
    }
}
