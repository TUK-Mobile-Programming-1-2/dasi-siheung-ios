import SwiftUI

struct ReceivedRequestsView: View {
    @Bindable var model: ProviderModel
    @State private var showsCalendar = false
    @State private var selectedDay = ExploreDate.today

    private var scoped: [ApplicationSummaryDTO] {
        model.requests.filter { model.requestSpaceID == nil || $0.spaceId == model.requestSpaceID }
    }

    private var selectedSpaceTitle: String {
        guard let id = model.requestSpaceID else { return "모든 공간" }
        return model.spaces.first { $0.id == id }?.title ?? "선택한 공간"
    }

    var body: some View {
        let grouped = Dictionary(grouping: scoped, by: \.providerStatus)
        let rows = grouped[model.requestStatus] ?? []
        let showsBookings = model.requestStatus == .approved && showsCalendar

        VStack(spacing: 0) {
            if model.requestSpaceID != nil {
                HStack(spacing: DsSpace.sm) {
                    Text("\(selectedSpaceTitle)의 신청만 보고 있어요")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("전체 공간 보기") {
                        model.requestSpaceID = nil
                    }
                    .dsTypography(DsType.captionBold)
                    .foregroundStyle(DsColor.pointText)
                    .frame(minHeight: 36)
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 8)
            } else if model.spaces.count > 1 {
                HStack {
                    Menu {
                        Button {
                            model.requestSpaceID = nil
                        } label: {
                            Label("모든 공간", systemImage: "checkmark")
                        }
                        ForEach(model.spaces, id: \.id) { space in
                            Button {
                                model.requestSpaceID = space.id
                            } label: {
                                Text(space.title ?? "이름 없는 공간")
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(selectedSpaceTitle)
                                .dsTypography(DsType.label)
                                .foregroundStyle(DsColor.text)
                                .lineLimit(1)
                            DsIcon(.chevronDown, size: 14, color: DsColor.textSub)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .background(DsColor.surfaceRaised, in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(DsColor.line, lineWidth: 1)
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 8)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DsSpace.sm) {
                    ForEach(ProviderRequestStatus.allCases, id: \.self) { status in
                        let selected = model.requestStatus == status
                        let count = grouped[status]?.count ?? 0
                        Button {
                            model.requestStatus = status
                        } label: {
                            Text("\(status.title) \(count)")
                                .dsTypography(selected ? DsType.captionBold : DsType.captionMedium)
                                .foregroundStyle(selected ? DsColor.bg : DsColor.textSub)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(selected ? DsColor.text : DsColor.surface, in: Capsule())
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 6)
            }

            if model.requestStatus == .approved {
                DsPillSegmented(options: ["목록", "달력"], selectedIndex: showsCalendar ? 1 : 0) {
                    showsCalendar = $0 == 1
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("예약 보기")
                .padding(.horizontal, DsSpace.gutter)
                .padding(.bottom, 8)
            }

            if !model.loaded {
                if let error = model.listError {
                    DsErrorState(
                        message: error,
                        title: "목록을 불러오지 못했어요",
                        onRetry: { Task { await model.load() } }
                    )
                    .padding(.horizontal, DsSpace.gutter)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack {
                        DsSpinner(size: 28, color: DsColor.point)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else if !showsBookings && rows.isEmpty && model.listError == nil {
                VStack {
                    Text("\(model.requestStatus.title) 신청이 없어요")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ProviderListFeedback(model: model)

                        if showsBookings {
                            ProviderBookingsCalendar(rows: rows, selectedDay: $selectedDay) { model.push(.review($0)) }
                        } else {
                            ForEach(rows, id: \.id) { row in
                                Button {
                                    model.push(.review(row.id))
                                } label: {
                                    requestListRow(row)
                                        .padding(16)
                                        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 16))
                                }
                                .buttonStyle(DsPressButtonStyle(cornerRadius: 16))
                            }
                        }
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.vertical, 12)
                }
                .refreshable { await model.load() }
                .dsScrollEdgeEffect(.all)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg)
        .task { await model.load() }
    }

    private func requestListRow(_ row: ApplicationSummaryDTO) -> some View {
        let start = row.startDate.replacingOccurrences(of: "-", with: ".")
        let end = row.endDate.replacingOccurrences(of: "-", with: ".")
        let warningText: String? = {
            guard row.providerStatus == .pending else { return nil }
            switch row.negotiationStatus {
            case "WAITING_APPLICANT": return "상대 답변 대기 중"
            case "WAITING_PROVIDER": return "제안 답변 필요"
            case "OFFER_REJECTED": return "가격 제안 거절됨"
            case "NONE", "AGREED": return nil
            default: return "가격 협의 중"
            }
        }()

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(row.applicantName) · 창작자")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(row.spaceTitle) · \(start) ~ \(end)")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                if let warningText {
                    Text(warningText)
                        .dsTypography(DsType.captionBold)
                        .foregroundStyle(DsColor.warning)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(ExploreFormat.won(row.totalPrice))
                .dsTypography(DsType.labelBold)
                .foregroundStyle(DsColor.text)
        }
    }
}

struct ProviderRequestRow: View {
    let row: ApplicationSummaryDTO
    var headcount: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(row.activityTitle.isEmpty ? row.spaceTitle : row.activityTitle)
                .dsTypography(DsType.subhead)
                .foregroundStyle(DsColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(
                [row.applicantName, row.spaceTitle, headcount.map { "\($0)명" } ?? ""]
                    .filter { !$0.isEmpty }
                    .joined(separator: " · ")
            )
            .dsTypography(DsType.captionStrong)
            .foregroundStyle(DsColor.textSub)

            HStack(spacing: DsSpace.sm) {
                Text("\(row.startDate) ~ \(row.endDate)")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(ExploreFormat.won(row.totalPrice))
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
            }

            if ["WAITING_PROVIDER", "WAITING_APPLICANT"].contains(row.negotiationStatus) {
                DsBadge("가격 협의 중", color: DsColor.pointText, background: DsColor.pointTint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

@MainActor @Observable
final class ProviderRequestReviewModel {
    let workspace: ProviderModel
    let id: Int64
    var request: ApplicationDTO?
    var related: [ApplicationSummaryDTO] = []
    var blocked = false
    var checksReady = false
    var requestIsCurrent = false
    var error: String?
    var actionError: String?
    private var generation = 0

    init(workspace: ProviderModel, id: Int64) {
        self.workspace = workspace
        self.id = id
    }

    func load() async {
        generation += 1
        let ticket = generation
        checksReady = false
        requestIsCurrent = false
        error = nil
        do {
            let target = try await workspace.api.send(Endpoints.application(id: id))
            try Task.checkCancellation()
            guard ticket == generation else { return }
            request = target
            requestIsCurrent = true
            guard target.providerStatus == .pending else { return }
            guard let spaceID = target.space?.id, let applicant = target.applicant?.id else {
                error = "공간 또는 신청자 정보를 확인할 수 없어요"
                return
            }
            let api = workspace.api
            async let others = api.all(id: \ApplicationSummaryDTO.id) {
                Endpoints.providerApplications(spaceId: spaceID, page: $0, size: $1)
            }
            async let blocks = api.all(id: \BlockedMemberDTO.id) { Endpoints.blocks(page: $0, size: $1) }
            let (fresh, blockedList) = try await (others, blocks)
            try Task.checkCancellation()
            guard ticket == generation else { return }
            related = fresh
            blocked = blockedList.contains { $0.id == applicant }
            checksReady = true
        } catch {
            if !Task.isCancelled, ticket == generation { self.error = ProviderRules.message(error) }
        }
    }

    func decide(_ endpoint: Endpoint<ApplicationDTO>, message: String) async {
        guard !workspace.submitting, requestIsCurrent, request?.providerStatus == .pending else { return }
        requestIsCurrent = false
        generation += 1
        workspace.invalidate()
        workspace.submitting = true
        actionError = nil
        defer { workspace.submitting = false }
        do {
            request = try await workspace.api.send(endpoint)
            workspace.show(message)
        } catch {
            actionError = ProviderRules.message(error, mutation: true)
        }
        await load()
        await workspace.load()
    }

    func openChat() async {
        guard !workspace.submitting, let request else { return }
        if let id = request.conversationId, id > 0 {
            workspace.push(.chat(id))
            return
        }
        workspace.submitting = true
        do {
            let room = try await workspace.api.send(Endpoints.openApplicationConversation(id: id))
            self.request?.conversationId = room.id
            workspace.submitting = false
            workspace.push(.chat(room.id))
        } catch {
            actionError = ProviderRules.message(error, mutation: true)
            workspace.submitting = false
            await load()
        }
    }
}

struct ProviderRequestReviewView: View {
    private enum Decision: String, Identifiable {
        case approve = "승인", reject = "신청 거절", acceptOffer = "제안 수락"
        case counter = "역제안", rejectOffer = "제안 거절"
        var id: Self { self }
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model: ProviderRequestReviewModel
    @State private var decision: Decision?
    @State private var retry = 0
    @State private var planExpanded = false

    init(model: ProviderModel, id: Int64) {
        _model = State(initialValue: ProviderRequestReviewModel(workspace: model, id: id))
    }

    var body: some View {
        VStack(spacing: 0) {
            if let request = model.request {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if let actionError = model.actionError {
                            inlineBanner(actionError, isError: true)
                                .padding(.horizontal, DsSpace.gutter)
                                .padding(.top, 12)
                        }

                        if let error = model.error {
                            HStack(spacing: DsSpace.sm) {
                                Text(error)
                                    .dsTypography(DsType.captionMedium)
                                    .foregroundStyle(DsColor.danger)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                DsCompactButton("다시 읽기") { retry += 1 }
                            }
                            .padding(12)
                            .background(DsColor.pointTint, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                            .padding(.horizontal, DsSpace.gutter)
                            .padding(.top, 12)
                        }

                        applicantHeader(request)
                            .padding(.horizontal, DsSpace.gutter)
                            .padding(.top, 12)
                            .padding(.bottom, 20)

                        summaryCard(request)
                            .padding(.horizontal, DsSpace.gutter)
                            .padding(.bottom, 24)

                        bandDivider

                        planSection(request)
                            .padding(.horizontal, DsSpace.gutter)
                            .padding(.vertical, 20)

                        bandDivider

                        if !request.offers.isEmpty {
                            offersSection(request)
                                .padding(.horizontal, DsSpace.gutter)
                                .padding(.vertical, 24)

                            bandDivider
                        }

                        if request.providerStatus == .pending {
                            approvalChecksSection(request)
                                .padding(.horizontal, DsSpace.gutter)
                                .padding(.vertical, 24)
                        } else {
                            processedStatusSection(request)
                                .padding(.horizontal, DsSpace.gutter)
                                .padding(.vertical, 24)
                        }
                    }
                }
                .dsScrollEdgeEffect(.all)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if request.providerStatus == .pending {
                    bottomActionsBar(request)
                }
            } else if let error = model.error {
                DsErrorState(message: error, onRetry: { retry += 1 })
                    .padding(.horizontal, DsSpace.gutter)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 12) {
                    DsSpinner(size: 28, color: DsColor.point)
                    Text("신청서를 불러오는 중")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("받은 신청 검토")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(model.workspace.submitting)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await model.openChat() }
                } label: {
                    HStack(spacing: 4) {
                        DsIcon(.chat, size: 16, color: DsColor.pointText)
                        Text("채팅")
                            .dsTypography(DsType.labelBold)
                            .foregroundStyle(DsColor.pointText)
                    }
                }
                .disabled(model.workspace.submitting || model.request == nil)
            }
        }
        .task(id: retry) { await model.load() }
        .refreshable { if !model.workspace.submitting { await model.load() } }
        .overlay {
            if let request = model.request, decision == .approve || decision == .acceptOffer {
                let candidates = model.related.filter { $0.status == "PENDING" || $0.status == "APPROVED" }
                let overlapCount = candidates.compactMap { ProviderRules.overlap(request, $0) }.count
                if decision == .approve {
                    DsDialog(
                        title: "이 신청을 승인할까요?",
                        message: overlapCount == 0
                            ? "승인하면 예약이 확정돼요."
                            : "겹치는 신청 \(overlapCount)건은 자동 마감돼요.",
                        confirmLabel: "승인하기",
                        dismissLabel: "취소",
                        onConfirm: {
                            decision = nil
                            Task { await submit(.approve, id: request.id, amount: nil, note: nil) }
                        },
                        onDismiss: { decision = nil }
                    )
                } else {
                    DsDialog(
                        title: "\(ExploreFormat.won(request.pendingOfferAmount ?? 0))으로 합의할까요?",
                        message: "합의해도 예약은 아직 확정되지 않아요. 합의 후 승인해 주세요.",
                        confirmLabel: "제안 수락",
                        dismissLabel: "취소",
                        onConfirm: {
                            decision = nil
                            Task { await submit(.acceptOffer, id: request.id, amount: nil, note: nil) }
                        },
                        onDismiss: { decision = nil }
                    )
                }
            }
        }
        .sheet(item: Binding(
            get: {
                guard let decision, decision != .approve && decision != .acceptOffer else { return nil }
                return decision
            },
            set: { decision = $0 }
        )) { decision in
            if let request = model.request {
                ProviderDecisionSheet(
                    title: decision.rawValue,
                    amount: decision == .counter,
                    noteLimit: decision == .reject ? 500 : ([.counter, .rejectOffer].contains(decision) ? 300 : nil),
                    required: decision == .reject,
                    prompt: prompt(decision, request),
                    ceiling: request.listTotalPrice
                ) { amount, note in
                    await submit(decision, id: request.id, amount: amount, note: note)
                }
                .interactiveDismissDisabled(model.workspace.submitting)
            }
        }
    }

    private var bandDivider: some View {
        Rectangle()
            .fill(DsColor.surface)
            .frame(maxWidth: .infinity)
            .frame(height: 8)
            .accessibilityHidden(true)
    }

    private func inlineBanner(_ text: String, isError: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            DsIcon(.alert, size: 16, color: isError ? DsColor.danger : DsColor.warning)
                .padding(.top, 1)
            Text(text)
                .dsTypography(DsType.captionMedium)
                .foregroundStyle(isError ? DsColor.danger : DsColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
    }

    private func applicantHeader(_ request: ApplicationDTO) -> some View {
        let name = request.applicant?.name.trimmed.isEmpty == false ? request.applicant!.name : "신청자"
        let title = request.activityTitle.isEmpty ? "공간 이용 신청" : request.activityTitle

        return HStack(spacing: 12) {
            DsAvatar(initial: String(name.prefix(1)), size: 52, gradient: false)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(name) · 창작자")
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                Text(title)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            statusBadge(request)
        }
    }

    @ViewBuilder
    private func statusBadge(_ request: ApplicationDTO) -> some View {
        switch request.providerStatus {
        case .pending:
            switch request.negotiationStatus {
            case "WAITING_APPLICANT":
                DsBadge("상대 답변 대기 중", color: DsColor.warning, background: DsColor.pointTint)
            case "WAITING_PROVIDER":
                DsBadge("가격 협의 중", color: DsColor.pointText, background: DsColor.pointTint)
            case "OFFER_REJECTED":
                DsBadge("제안 거절", color: DsColor.warning, background: DsColor.pointTint)
            case "AGREED":
                DsBadge("합의 완료", color: DsColor.pointText, background: DsColor.pointTint)
            case "NONE":
                DsBadge("신규 접수", color: DsColor.pointText, background: DsColor.pointTint)
            default:
                DsBadge("가격 협의 확인 중", color: DsColor.warning, background: DsColor.pointTint)
            }
        case .approved:
            DsBadge("예약 확정", color: DsColor.pointText, background: DsColor.pointTint)
        case .closed:
            DsBadge("자동 마감", color: DsColor.textSub, background: DsColor.surface)
        case .rejected:
            DsBadge("거절", color: DsColor.danger, background: DsColor.surface)
        case .cancelled:
            DsBadge("신청 취소", color: DsColor.textSub, background: DsColor.surface)
        default:
            DsBadge(
                ProviderRequestStatus(rawValue: request.status)?.title ?? "알 수 없는 상태",
                color: DsColor.textSub,
                background: DsColor.surface
            )
        }
    }

    private func summaryCard(_ request: ApplicationDTO) -> some View {
        let isNegotiating = request.providerStatus == .pending
            && ["WAITING_PROVIDER", "WAITING_APPLICANT", "OFFER_REJECTED"].contains(request.negotiationStatus)
        let startText = request.startDate.replacingOccurrences(of: "-", with: ".")
        let endShort: String = {
            let parts = request.endDate.split(separator: "-")
            return parts.count == 3 ? "\(parts[1]).\(parts[2])" : request.endDate.replacingOccurrences(of: "-", with: ".")
        }()

        return VStack(alignment: .leading, spacing: 10) {
            if let space = request.space {
                DsKeyValueRow(label: "공간", value: space.title)
            }
            DsKeyValueRow(label: "희망 기간", value: "\(startText) ~ \(endShort) (\(request.days)일)")
            if let code = request.activityType?.trimmed, !code.isEmpty {
                DsKeyValueRow(label: "활동 종류", value: ExploreActivity(rawValue: code)?.label ?? code)
            }
            DsKeyValueRow(label: "예상 인원", value: "\(request.headcount)명")
            if request.listDailyPrice > 0 {
                DsKeyValueRow(label: "1일 이용료", value: ExploreFormat.won(request.listDailyPrice))
            }
            if request.listTotalPrice != request.totalPrice {
                DsKeyValueRow(label: "정가 합계", value: ExploreFormat.won(request.listTotalPrice))
            }
            if let createdAt = request.createdAt?.trimmed, createdAt.count >= 10 {
                DsKeyValueRow(label: "신청일", value: String(createdAt.prefix(10)))
            }
            if let reason = request.statusReason, !reason.trimmed.isEmpty {
                DsKeyValueRow(label: "사유", value: reason)
            }
            DsDivider()
            HStack {
                Text(isNegotiating ? "현재 협의 금액" : "최종 합의 금액")
                    .dsTypography(DsType.captionBold)
                    .foregroundStyle(DsColor.text)
                Spacer()
                Text(ExploreFormat.won(request.totalPrice))
                    .dsTypography(DsType.price)
                    .foregroundStyle(DsColor.text)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))
    }

    private func planSection(_ request: ApplicationDTO) -> some View {
        let hasPlan = !request.plan.trimmed.isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("활동 계획서")
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)

                if hasPlan {
                    Button {
                        planExpanded.toggle()
                    } label: {
                        HStack(spacing: 4) {
                            Text(planExpanded ? "접기" : "전체 보기")
                                .dsTypography(DsType.captionMedium)
                                .foregroundStyle(DsColor.textSub)
                            DsIcon(
                                planExpanded ? .chevronDown : .chevronRight,
                                size: 14,
                                color: DsColor.textSub
                            )
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            if hasPlan {
                Text(request.plan)
                    .dsTypography(DsType.labelRegular)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(planExpanded ? nil : 3)
            } else {
                Text("등록된 계획서가 없어요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
        }
    }

    private func offersSection(_ request: ApplicationDTO) -> some View {
        let sortedOffers = request.offers.sorted { ($0.createdAt ?? "") < ($1.createdAt ?? "") }
        return VStack(alignment: .leading, spacing: 10) {
            Text("가격 제안 내역")
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
                .accessibilityAddTraits(.isHeader)

            let rows = sortedOffers.map { offer in
                let fromMe = offer.proposerSide == "PROVIDER"
                let who = fromMe
                    ? "내 제안"
                    : (offer.proposerName.trimmed.isEmpty ? "신청자" : offer.proposerName)
                return DsOfferRow(
                    fromMe: fromMe,
                    who: who,
                    amount: ExploreFormat.won(offer.amount),
                    message: offer.message ?? "",
                    at: formatOfferTimestamp(offer.createdAt),
                    accepted: offer.acceptedAt != nil,
                    rejected: offer.rejectedAt != nil,
                    rejectionMessage: offer.rejectionMessage ?? ""
                )
            }
            DsOfferHistory(rows)
        }
    }

    private func formatOfferTimestamp(_ iso: String?) -> String {
        guard let iso, iso.count >= 16 else { return ExploreDate.ago(iso) }
        let start = iso.index(iso.startIndex, offsetBy: 5)
        let dateEnd = iso.index(iso.startIndex, offsetBy: 10)
        let timeStart = iso.index(iso.startIndex, offsetBy: 11)
        let timeEnd = iso.index(iso.startIndex, offsetBy: 16)
        let mdPart = iso[start..<dateEnd].replacingOccurrences(of: "-", with: ".")
        let hmPart = iso[timeStart..<timeEnd]
        return "\(mdPart) \(hmPart)"
    }

    private func approvalChecksSection(_ request: ApplicationDTO) -> some View {
        let candidates = model.related.filter { $0.status == "PENDING" || $0.status == "APPROVED" }
        let overlaps: [(other: ApplicationSummaryDTO, kind: String)] = candidates.compactMap { other in
            guard let kind = ProviderRules.overlap(request, other) else { return nil }
            return (other, kind)
        }
        let blocker = ProviderRules.approvalError(request, requests: model.related, blocked: model.blocked)

        return VStack(alignment: .leading, spacing: 12) {
            Text("승인 전 확인")
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
                .accessibilityAddTraits(.isHeader)

            switch request.negotiationStatus {
            case "WAITING_PROVIDER":
                Text("신청자가 가격을 제안했어요. 합의해야 승인할 수 있어요")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.warning)
                if let amount = request.pendingOfferAmount {
                    DsKeyValueRow(label: "제안 금액", value: ExploreFormat.won(amount))
                }
            case "WAITING_APPLICANT":
                Text("상대 답변 대기 중")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.warning)
                Text("보낸 제안에 신청자의 답을 기다리고 있어요. 답이 오면 승인할 수 있어요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                if let amount = request.pendingOfferAmount {
                    DsKeyValueRow(label: "보낸 제안 금액", value: ExploreFormat.won(amount))
                }
            case "OFFER_REJECTED":
                Text("가격 제안이 거절됐어요")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.warning)
                Text("현재 금액(\(ExploreFormat.won(request.totalPrice)))으로 바로 승인하거나 다시 가격을 제안할 수 있어요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            case "NONE", "AGREED":
                EmptyView()
            default:
                Text("가격 협의 상태를 확인하지 못해 승인할 수 없어요")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.warning)
            }

            if model.blocked {
                HStack(spacing: 8) {
                    DsIcon(.block, size: 18, color: DsColor.danger)
                    Text("차단한 신청자")
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.danger)
                }
            }

            if let blocker {
                Text(blocker)
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.danger)
            } else if !model.checksReady {
                HStack(spacing: 8) {
                    DsSpinner(size: 16, color: DsColor.point)
                    Text("겹치는 신청과 차단 여부를 확인하고 있어요")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            } else if overlaps.isEmpty {
                Text("겹치는 신청이 없어요")
                    .dsTypography(DsType.captionMedium)
                    .foregroundStyle(DsColor.success)
            }

            if !overlaps.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        DsIcon(.alert, size: 18, color: DsColor.warning)
                        Text("겹치는 신청 \(overlaps.count)건이 있어요")
                            .dsTypography(DsType.labelBold)
                            .foregroundStyle(DsColor.warning)
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(overlaps.enumerated()), id: \.element.other.id) { index, item in
                            if index > 0 {
                                DsDivider()
                            }
                            let isConfirmed = item.other.status == "APPROVED"
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(item.other.applicantName) · 창작자")
                                        .dsTypography(DsType.captionBold)
                                        .foregroundStyle(isConfirmed ? DsColor.danger : DsColor.text)
                                    Text("\(item.other.startDate) ~ \(item.other.endDate)")
                                        .dsTypography(DsType.caption)
                                        .foregroundStyle(isConfirmed ? DsColor.danger : DsColor.textSub)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)

                                if isConfirmed {
                                    DsBadge("예약 확정", color: DsColor.danger, background: DsColor.surfaceRaised)
                                }
                                DsBadge(
                                    item.kind,
                                    color: isConfirmed ? DsColor.danger : DsColor.warning,
                                    background: DsColor.pointTint
                                )
                            }
                            .padding(12)
                        }
                    }
                    .background(DsColor.surfaceRaised, in: RoundedRectangle(cornerRadius: 12))

                    Text("일부만 겹쳐도 승인 시 검토 전 신청은 자동 마감돼요.")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.warning)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DsColor.pointTint, in: RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private func processedStatusSection(_ request: ApplicationDTO) -> some View {
        let statusInfo: (text: String, color: Color) = {
            switch request.providerStatus {
            case .approved: return ("예약이 확정된 신청이에요", DsColor.success)
            case .closed:
                let message = request.status == "PENDING"
                    ? "이용 시작일이 지나 자동 마감된 신청이에요"
                    : "다른 신청이 확정되어 자동 마감된 신청이에요"
                return (message, DsColor.textSub)
            case .rejected: return ("거절한 신청이에요", DsColor.danger)
            case .cancelled: return ("신청자가 취소한 신청이에요", DsColor.textSub)
            default: return (ProviderRequestStatus(rawValue: request.status)?.title ?? "알 수 없는 상태", DsColor.textSub)
            }
        }()

        return VStack(alignment: .leading, spacing: 10) {
            Text("처리 상태")
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
                .accessibilityAddTraits(.isHeader)

            Text(statusInfo.text)
                .dsTypography(DsType.labelBold)
                .foregroundStyle(statusInfo.color)

            if let reason = request.statusReason, !reason.trimmed.isEmpty {
                DsKeyValueRow(label: "사유", value: reason)
            }
            if let decidedAt = request.decidedAt, !decidedAt.trimmed.isEmpty {
                DsKeyValueRow(label: "처리일", value: String(decidedAt.prefix(10)))
            }
        }
    }

    private func bottomActionsBar(_ request: ApplicationDTO) -> some View {
        let blocker = ProviderRules.approvalError(request, requests: model.related, blocked: model.blocked)
        let rowLayout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))

        return DsBottomCta {
            if request.providerAnswersOffer {
                rowLayout {
                    if request.providerCanOffer {
                        DsButton("역제안", style: .secondary, enabled: model.requestIsCurrent) {
                            decision = .counter
                        }
                    }
                    DsButton("제안 수락", style: .primary, enabled: model.requestIsCurrent) {
                        decision = .acceptOffer
                    }
                }
                rowLayout {
                    outlineDangerButton("신청 거절", enabled: model.requestIsCurrent) {
                        decision = .reject
                    }
                    DsButton("제안 거절", style: .secondary, enabled: model.requestIsCurrent) {
                        decision = .rejectOffer
                    }
                }
            } else {
                rowLayout {
                    DsButton("거절", style: .secondary, enabled: model.requestIsCurrent) {
                        decision = .reject
                    }
                    .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : (request.providerCanOffer ? 84 : 104))

                    if request.providerCanOffer {
                        DsButton("다시 제안", style: .secondary, enabled: model.requestIsCurrent) {
                            decision = .counter
                        }
                    }
                    DsButton("승인하기", style: .primary, enabled: model.checksReady && blocker == nil) {
                        decision = .approve
                    }
                }
            }
        }
    }

    private func outlineDangerButton(_ label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .dsTypography(DsType.heading)
                .foregroundStyle(enabled ? DsColor.danger : DsColor.danger.opacity(0.4))
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(DsColor.surfaceRaised, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                .overlay {
                    RoundedRectangle(cornerRadius: DsRadius.sm)
                        .strokeBorder(DsColor.line, lineWidth: 1)
                }
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
        .disabled(!enabled)
    }

    private func prompt(_ decision: Decision, _ request: ApplicationDTO) -> String {
        switch decision {
        case .approve: "승인하면 이용 기간이 겹치는 검토 전 신청은 자동으로 마감돼요."
        case .reject: "신청자에게 거절 사유가 전달돼요."
        case .acceptOffer: "\(ExploreFormat.won(request.pendingOfferAmount ?? 0))으로 합의할까요?"
        case .counter: "전체 이용 기간의 정가 합계 \(ExploreFormat.won(request.listTotalPrice)) 이하로 제안해 주세요."
        case .rejectOffer: "가격 제안을 거절해도 신청은 검토 전 상태로 남아요."
        }
    }

    private func submit(_ decision: Decision, id: Int64, amount: Int?, note: String?) async {
        guard let request = model.request, request.id == id, request.providerStatus == .pending else { return }
        switch decision {
        case .approve:
            guard model.checksReady, ProviderRules.approvalError(request, requests: model.related, blocked: model.blocked) == nil else { return }
            await model.decide(Endpoints.approveApplication(id: id), message: "신청을 승인했어요")
        case .reject:
            guard let note else { return }
            await model.decide(Endpoints.rejectApplication(id: id, body: RejectApplicationRequest(reason: note)), message: "신청을 거절했어요")
        case .acceptOffer:
            guard request.providerAnswersOffer else { return }
            await model.decide(Endpoints.acceptOffer(id: id), message: "가격에 합의했어요. 이제 승인할 수 있어요")
        case .counter:
            guard request.providerCanOffer, let amount, (1...request.listTotalPrice).contains(amount) else { return }
            await model.decide(Endpoints.offer(id: id, body: PriceOfferRequest(amount: amount, message: note)), message: "역제안을 보냈어요")
        case .rejectOffer:
            guard request.providerAnswersOffer else { return }
            await model.decide(Endpoints.rejectOffer(id: id, body: RejectOfferRequest(message: note)), message: "가격 제안을 거절했어요")
        }
    }
}

private struct ProviderDecisionSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let amount: Bool
    let noteLimit: Int?
    let required: Bool
    let prompt: String
    let ceiling: Int
    let send: (Int?, String?) async -> Void

    @State private var price = ""
    @State private var note = ""
    @State private var error: String?
    @State private var sending = false

    private var priceHelper: String {
        let ceilingText = "정가 합계 \(ExploreFormat.won(ceiling)) 이하"
        let formatted = DsWonFormatter.format(price)
        return formatted.isEmpty ? ceilingText : "\(formatted) · \(ceilingText)"
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(prompt)
                            .dsTypography(DsType.body)
                            .foregroundStyle(DsColor.textSub)

                        if amount {
                            DsInputField(
                                text: $price,
                                label: "제안 금액 (원)",
                                placeholder: "금액을 입력해 주세요",
                                helper: priceHelper,
                                helperColor: DsWonFormatter.format(price).isEmpty ? DsColor.textSub : DsColor.pointText,
                                keyboardType: .numberPad
                            )
                        }

                        if let noteLimit {
                            DsInputField(
                                text: $note,
                                label: required ? "거절 사유" : "한마디 (선택)",
                                placeholder: required ? "신청자에게 전달할 사유를 입력해 주세요" : "함께 전달할 말이 있다면 적어 주세요",
                                helper: "\(note.trimmed.utf16.count) / \(noteLimit)",
                                singleLine: false,
                                minHeight: 100
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.vertical, 20)
                }
                .dsScrollEdgeEffect(.all)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                DsBottomCta {
                    if let error {
                        Text(error)
                            .dsTypography(DsType.captionMedium)
                            .foregroundStyle(DsColor.danger)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    DsPrimaryButton(title, enabled: !sending, loading: sending) {
                        submit()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DsColor.bg.ignoresSafeArea())
            .disabled(sending)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                        .disabled(sending)
                }
            }
        }
        .tint(DsColor.text)
        .interactiveDismissDisabled(sending)
    }

    private func submit() {
        if amount, let issue = ProviderRules.offerError(price, ceiling: ceiling) { error = issue; return }
        let text = note.trimmed
        if required && text.isEmpty { error = "거절 사유를 입력해 주세요"; return }
        if let noteLimit, text.utf16.count > noteLimit {
            error = required ? "거절 사유는 \(noteLimit)자까지 쓸 수 있어요" : "한마디는 \(noteLimit)자까지 쓸 수 있어요"
            return
        }
        error = nil
        sending = true
        Task {
            await send(amount ? Int(price) : nil, text.isEmpty ? nil : text)
            dismiss()
        }
    }
}
