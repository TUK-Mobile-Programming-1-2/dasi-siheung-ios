import SwiftUI

struct ProviderSpacesView: View {
    let model: ProviderModel
    let openRequests: (Int64?) -> Void

    private enum Filter: String, CaseIterable {
        case all = "전체 공간", published = "공개 중", review = "검수 중", requests = "대기 신청"
    }

    @State private var filter = Filter.all
    @State private var confirmation: ProviderSpaceSummaryResponse?
    @State private var loadingEditID: Int64?

    private var pending: [ApplicationSummaryDTO] { model.requests.filter { $0.providerStatus == .pending } }
    private var published: [ProviderSpaceSummaryResponse] { model.spaces.filter { $0.status == "PUBLISHED" } }
    private var inReview: [ProviderSpaceSummaryResponse] {
        model.spaces.filter { ProviderSpaceStatus(rawValue: $0.status)?.inReview == true }
    }
    private var filtered: [ProviderSpaceSummaryResponse] {
        switch filter {
        case .all, .requests: model.spaces
        case .published: published
        case .review: inReview
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topHeaderRow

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
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        summaryStatsCard

                        let reviewTitle: String = {
                            if let count = model.reviewCount, count > 0 {
                                return "받은 후기 · 답글 대기 \(count)"
                            }
                            return "받은 후기"
                        }()
                        ProviderCardButton(reviewTitle, style: .secondary) {
                            model.push(.reviews(nil))
                        }

                        HStack {
                            Text(filter.rawValue)
                                .dsTypography(DsType.subhead)
                                .foregroundStyle(DsColor.text)
                            Spacer()
                            Button("전체 보기") {
                                filter = .all
                            }
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.pointText)
                            .frame(minHeight: 36)
                        }
                        .padding(.top, 4)

                        ProviderListFeedback(model: model)

                        if filter == .requests {
                            if pending.isEmpty && model.loaded {
                                emptyCard(
                                    title: "대기 중인 신청이 없어요",
                                    subtitle: nil
                                )
                            }
                            ForEach(model.spaces, id: \.id) { space in
                                let rows = pending.filter { $0.spaceId == space.id }
                                if !rows.isEmpty {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Button {
                                            model.push(.spaceInfo(space.id))
                                        } label: {
                                            HStack(spacing: DsSpace.md) {
                                                DsImage(url: ExploreFormat.media(space.thumbnailUrl), cornerRadius: 8)
                                                    .frame(width: 64, height: 64)
                                                VStack(alignment: .leading, spacing: 4) {
                                                    Text(space.title ?? "공간 정보 확인")
                                                        .dsTypography(DsType.bodyMedium)
                                                        .foregroundStyle(DsColor.text)
                                                        .lineLimit(1)
                                                    Text("대기 신청 \(rows.count)건")
                                                        .dsTypography(DsType.captionMedium)
                                                        .foregroundStyle(DsColor.pointText)
                                                }
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                DsIcon(.chevronRight, size: 20, color: DsColor.textSub)
                                            }
                                            .padding(12)
                                            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 12))
                                        }
                                        .buttonStyle(DsPressButtonStyle(cornerRadius: 12))

                                        ForEach(rows, id: \.id) { row in
                                            Button {
                                                model.push(.review(row.id))
                                            } label: {
                                                pendingRequestRow(row)
                                                    .padding(16)
                                                    .background(
                                                        DsColor.surfaceRaised,
                                                        in: RoundedRectangle(cornerRadius: 12)
                                                    )
                                            }
                                            .buttonStyle(DsPressButtonStyle(cornerRadius: 12))
                                        }
                                    }
                                    .padding(.bottom, 8)
                                }
                            }
                        } else {
                            if filtered.isEmpty && model.loaded {
                                emptyCard(
                                    title: emptyTitle,
                                    subtitle: filter == .all ? "첫 공간을 등록하면 검수 후 창작자에게 공개돼요" : nil
                                )
                            }
                            ForEach(filtered, id: \.id) { space in
                                spaceCard(space)
                            }
                        }

                        registerCard
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.vertical, 12)
                }
                .refreshable { await model.load() }
                .dsScrollEdgeEffect(.all)
            }
        }
        .background(DsColor.bg)
        .toolbar(.hidden, for: .navigationBar)
        .disabled(model.submitting || loadingEditID != nil)
        .task { await model.load() }
        .task(id: filter == .requests ? model.listVersion : nil) {
            if filter == .requests { await model.loadHeads() }
        }
        .overlay {
            if loadingEditID != nil {
                ZStack {
                    DsColor.bg.opacity(0.9).ignoresSafeArea()
                    DsSpinner(size: 28, color: DsColor.point)
                }
            }
        }
        .overlay {
            if let space = confirmation, let label = ProviderSpaceStatus(rawValue: space.status)?.action {
                DsDialog(
                    title: "\(label) 요청을 보낼까요?",
                    message: "서버에 요청을 보낸 뒤 최신 검수·공개 상태를 확인해요.",
                    confirmLabel: "요청 보내기",
                    dismissLabel: "취소",
                    onConfirm: {
                        confirmation = nil
                        Task { await model.changeStatus(space) }
                    },
                    onDismiss: { confirmation = nil }
                )
            }
        }
    }

    private var topHeaderRow: some View {
        HStack(spacing: 8) {
            Text("내 공간")
                .dsTypography(DsType.display)
                .foregroundStyle(DsColor.text)
            DsBadge("제공자", color: DsColor.pointText, background: DsColor.pointTint)
            Spacer()
            DsIconButton(.bell, accessibilityLabel: "알림", tint: DsColor.text, iconSize: 22) {
                model.push(.inbox)
            }
        }
        .padding(.horizontal, DsSpace.gutter)
        .padding(.vertical, 12)
    }

    private func pendingRequestRow(_ row: ApplicationSummaryDTO) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("\(row.applicantName) · 창작자")
                .dsTypography(DsType.bodyMedium)
                .foregroundStyle(DsColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.activityTitle.isEmpty ? row.spaceTitle : row.activityTitle)
                .dsTypography(DsType.captionMedium)
                .foregroundStyle(DsColor.text)
            Text("\(row.startDate.replacingOccurrences(of: "-", with: ".")) ~ \(row.endDate.replacingOccurrences(of: "-", with: "."))")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Text(model.heads[row.id].map { "신청 인원 \($0)명" } ?? "신청 인원 정보 없음")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Text("신청 금액 \(ExploreFormat.won(row.totalPrice)) · 기간 전체")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyTitle: String {
        switch filter {
        case .all: "아직 등록한 공간이 없어요"
        case .published: "공개 중인 공간이 없어요"
        case .review: "검수 중인 공간이 없어요"
        case .requests: "대기 중인 신청이 없어요"
        }
    }

    private var summaryStatsCard: some View {
        HStack(spacing: 6) {
            statCell(published.count, label: "공개 중", countColor: DsColor.text, target: .published)
            Rectangle()
                .fill(DsColor.line)
                .frame(width: 1, height: 28)
            statCell(inReview.count, label: "검수 중", countColor: DsColor.text, target: .review)
            Rectangle()
                .fill(DsColor.line)
                .frame(width: 1, height: 28)
            statCell(pending.count, label: "대기 신청", countColor: DsColor.pointText, target: .requests)
        }
        .padding(8)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func statCell(_ count: Int, label: String, countColor: Color, target: Filter) -> some View {
        let selected = filter == target
        return Button {
            filter = target
        } label: {
            VStack(spacing: 2) {
                Text("\(count)")
                    .dsTypography(DsType.title)
                    .foregroundStyle(countColor)
                Text(label)
                    .dsTypography(DsType.captionMedium)
                    .foregroundStyle(DsColor.textSub)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(selected ? DsColor.pointTint : Color.clear, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func spaceCard(_ space: ProviderSpaceSummaryResponse) -> some View {
        let status = ProviderSpaceStatus(rawValue: space.status)
        let spacePendingCount = pending.filter { $0.spaceId == space.id }.count
        let needsResubmit = status == .revision || status == .onHold
        let shape = RoundedRectangle(cornerRadius: DsRadius.card)

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                model.push(.spaceInfo(space.id))
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .topLeading) {
                        DsImage(
                            url: ExploreFormat.media(space.thumbnailUrl),
                            contentDescription: "\(space.title ?? "이름 없는 공간") 대표 사진"
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 150)

                        Group {
                            if status == .published {
                                DsBadge(status?.title ?? "공개 중", color: DsColor.success, background: DsColor.surface)
                            } else {
                                DsBadge(
                                    status?.title ?? "알 수 없는 상태",
                                    color: DsColor.warning,
                                    background: DsColor.pointTint
                                )
                            }
                        }
                        .padding(12)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(space.title ?? "이름 없는 공간")
                            .dsTypography(DsType.subhead)
                            .foregroundStyle(DsColor.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("\(ExploreFormat.won(space.dailyPrice)) / 일 · 사진 \(space.photoCount)장 · 증빙 \(space.proofCount)건")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                        if status == .pending {
                            Text("관리자가 공간 정보와 제공 권한 증빙을 검수하고 있어요")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                .padding(.top, 2)
                        }
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.top, 14)
                    .padding(.bottom, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 10) {
                if needsResubmit, let reason = space.reviewComment, !reason.trimmed.isEmpty {
                    HStack(alignment: .top, spacing: DsSpace.sm) {
                        DsIcon(.alert, size: 16, color: DsColor.warning)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(status == .onHold ? "검수 보류 사유" : "보완 요청 사유")
                                .dsTypography(DsType.captionBold)
                                .foregroundStyle(DsColor.warning)
                            Text(reason)
                                .dsTypography(DsType.captionMedium)
                                .foregroundStyle(DsColor.text)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DsColor.pointTint, in: RoundedRectangle(cornerRadius: 12))
                }

                if needsResubmit {
                    ProviderCardButton("보완 내용 수정", style: .secondary) {
                        openEdit(space)
                    }
                    ProviderCardButton("다시 검수 요청", style: .primary) {
                        confirmation = space
                    }
                } else {
                    if spacePendingCount > 0 {
                        HStack(spacing: DsSpace.sm) {
                            DsIcon(.bell, size: 16, color: DsColor.pointText)
                            Text("새 신청 \(spacePendingCount)건이 검토를 기다리고 있어요")
                                .dsTypography(DsType.captionBold)
                                .foregroundStyle(DsColor.pointText)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(DsColor.pointTint, in: RoundedRectangle(cornerRadius: 12))
                    }

                    HStack(spacing: DsSpace.sm) {
                        ProviderCardButton(
                            "공간 수정",
                            style: .secondary,
                            enabled: status != nil && status != .hidden
                        ) {
                            openEdit(space)
                        }
                        ProviderCardButton("받은 신청 검토", style: .primary) {
                            openRequests(space.id)
                        }
                    }
                }

                if status == .published || status == .paused {
                    ProviderCardButton("이 공간 받은 후기", style: .secondary) {
                        model.push(.reviews(space.id))
                    }
                    if let action = status?.action {
                        ProviderCardButton(action, style: .secondary) {
                            confirmation = space
                        }
                    }
                }
            }
            .padding(.horizontal, DsSpace.gutter)
            .padding(.bottom, DsSpace.gutter)
        }
        .background(DsColor.surfaceRaised, in: shape)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(DsColor.line, lineWidth: 1)
        }
    }

    private var registerCard: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.card)
        return Button {
            model.edit(nil)
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(DsColor.pointTint)
                        .frame(width: 44, height: 44)
                    DsIcon(.plus, size: 22, color: DsColor.point)
                }
                Text("새 공간 등록하기")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                Text("빈 상가 정보를 올리면 검수 후 지도에 공개돼요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity)
            .contentShape(shape)
            .overlay {
                shape.strokeBorder(
                    DsColor.inactive,
                    style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                )
            }
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.card))
    }

    private func emptyCard(title: String, subtitle: String?) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .dsTypography(DsType.subhead)
                .foregroundStyle(DsColor.text)
            if let subtitle {
                Text(subtitle)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity)
    }

    private func openEdit(_ space: ProviderSpaceSummaryResponse) {
        guard loadingEditID == nil else { return }
        loadingEditID = space.id
        Task {
            defer { loadingEditID = nil }
            do {
                let detail = try await model.api.send(Endpoints.providerSpace(spaceId: space.id))
                try Task.checkCancellation()
                model.edit(detail)
            } catch {
                if !Task.isCancelled {
                    model.show(ProviderRules.message(error))
                }
            }
        }
    }
}

private struct ProviderCardButton: View {
    let label: String
    let style: DsButtonStyle
    let enabled: Bool
    let action: () -> Void

    init(
        _ label: String,
        style: DsButtonStyle = .secondary,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.style = style
        self.enabled = enabled
        self.action = action
    }

    var body: some View {
        let bg: Color = {
            let base = style == .primary ? DsColor.point : DsColor.surfaceRaised
            return (enabled || style != .primary) ? base : base.opacity(0.4)
        }()
        let fg: Color = {
            let base = style == .primary ? DsColor.onPoint : DsColor.text
            return enabled ? base : base.opacity(0.4)
        }()

        Button(action: action) {
            Text(label)
                .dsTypography(DsType.bodyBold)
                .foregroundStyle(fg)
                .lineLimit(1)
                .padding(.horizontal, DsSpace.md)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(bg, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                .overlay {
                    if style == .secondary {
                        RoundedRectangle(cornerRadius: DsRadius.sm)
                            .strokeBorder(DsColor.line, lineWidth: 1)
                    }
                }
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
        .disabled(!enabled)
    }
}

struct ProviderListFeedback: View {
    let model: ProviderModel
    var body: some View {
        if let error = model.listError {
            if model.loaded {
                HStack(spacing: DsSpace.sm) {
                    Text("목록이 최신 상태가 아니에요")
                        .dsTypography(DsType.captionMedium)
                        .foregroundStyle(DsColor.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    DsCompactButton("다시 읽기", style: .secondary) {
                        Task { await model.load() }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(DsColor.pointTint, in: RoundedRectangle(cornerRadius: 12))
            } else {
                DsErrorState(
                    message: error,
                    title: "목록을 불러오지 못했어요",
                    onRetry: { Task { await model.load() } }
                )
            }
        } else if !model.loaded {
            HStack {
                Spacer()
                DsSpinner(size: 24, color: DsColor.point)
                Spacer()
            }
            .padding(.vertical, 24)
        }
    }
}

struct ProviderSpaceInfoView: View {
    let model: ProviderModel
    let id: Int64
    @State private var space: ProviderSpaceResponse?
    @State private var options: Options?
    @State private var error: String?
    @State private var retry = 0
    @State private var page = 0
    @State private var showingPhotos = false

    private func buildingUseText(_ space: ProviderSpaceResponse) -> String {
        let code = space.buildingUse?.trimmed ?? ""
        if code.isEmpty { return "-" }
        let label = options?.buildingUses.first { $0.code == code }?.label ?? code
        if code == "ETC", let etc = space.buildingUseEtc?.trimmed, !etc.isEmpty {
            return "\(label) (\(etc))"
        }
        return label
    }

    var body: some View {
        Group {
            if let space {
                let photos = space.photos.sorted { $0.sortOrder < $1.sortOrder }
                let status = ProviderSpaceStatus(rawValue: space.status)
                let fullAddress = [space.address, space.buildingName, space.unitNumber]
                    .compactMap { $0?.trimmed }
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        heroPager(photos: photos, title: space.title ?? "이름 없는 공간")

                        VStack(alignment: .leading, spacing: 16) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .center, spacing: 8) {
                                    Text(space.title ?? "이름 없는 공간")
                                        .dsTypography(DsType.title)
                                        .foregroundStyle(DsColor.text)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    if status == .published {
                                        DsBadge(status?.title ?? "공개 중", color: DsColor.success, background: DsColor.surface)
                                    } else {
                                        DsBadge(status?.title ?? "알 수 없는 상태", color: DsColor.warning, background: DsColor.pointTint)
                                    }
                                }

                                if status == .published || status == .paused {
                                    DsCompactButton("이 공간 받은 후기 보기", style: .ghost) {
                                        model.push(.reviews(id))
                                    }
                                }

                                if let reason = space.reviewComment, !reason.trimmed.isEmpty {
                                    DsInfoNote(reason)
                                }
                            }

                            VStack(alignment: .leading, spacing: 12) {
                                DsKeyValueRow(label: "주소", value: fullAddress.isEmpty ? "-" : fullAddress)
                                DsKeyValueRow(label: "건축물 용도", value: buildingUseText(space))
                                if let area = space.areaSqm {
                                    DsKeyValueRow(label: "전용 면적", value: "\(area)㎡")
                                }
                                if let capacity = space.maxCapacity {
                                    DsKeyValueRow(label: "최대 수용 인원", value: "\(capacity)명")
                                }
                                DsKeyValueRow(label: "1일 이용료", value: ExploreFormat.won(space.dailyPrice))
                                DsKeyValueRow(label: "가격 협의", value: space.priceNegotiable ? "가능" : "불가")
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))

                            detailBlock("공간 소개") {
                                let description = ProviderDraft(space).description
                                Text(description.trimmed.isEmpty ? "등록된 공간 소개가 없어요" : description)
                                    .dsTypography(DsType.body)
                                    .foregroundStyle(description.trimmed.isEmpty ? DsColor.textSub : DsColor.text)
                            }

                            if let rules = space.rules, !rules.trimmed.isEmpty {
                                detailBlock("이용 수칙") {
                                    Text(rules)
                                        .dsTypography(DsType.body)
                                        .foregroundStyle(DsColor.textSub)
                                }
                            }

                            if !space.activityTypes.isEmpty {
                                detailBlock("허용 활동") {
                                    DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                                        ForEach(space.activityTypes, id: \.self) { code in
                                            tagPill(ExploreActivity(rawValue: code)?.label ?? code)
                                        }
                                    }
                                }
                            }

                            if !space.facilities.isEmpty {
                                detailBlock("보유 시설") {
                                    DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                                        ForEach(space.facilities, id: \.self) { code in
                                            tagPill(ExploreFormat.facilities[code] ?? code)
                                        }
                                    }
                                }
                            }

                            if !space.equipment.isEmpty {
                                detailBlock("빌려주는 비품") {
                                    VStack(spacing: 10) {
                                        ForEach(Array(space.equipment.enumerated()), id: \.offset) { _, item in
                                            DsKeyValueRow(label: item.name, value: "\(item.quantity)개")
                                        }
                                    }
                                    .padding(14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                                }
                            }

                            detailBlock("이용 가능 날짜") {
                                let ranges = ProviderRules.dateRanges(space.availableDates)
                                if ranges.isEmpty {
                                    Text("선택한 날짜가 없어요")
                                        .dsTypography(DsType.body)
                                        .foregroundStyle(DsColor.textSub)
                                } else {
                                    DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                                        ForEach(ranges, id: \.self) { range in
                                            tagPill(ProviderRules.dateLabel(range))
                                        }
                                    }
                                }
                            }

                            detailBlock("제공 권한 증빙") {
                                if space.proofs.isEmpty {
                                    Text("등록된 증빙이 없어요")
                                        .dsTypography(DsType.body)
                                        .foregroundStyle(DsColor.textSub)
                                } else {
                                    VStack(alignment: .leading, spacing: 8) {
                                        ForEach(space.proofs, id: \.id) { proof in
                                            let label = ProviderDraft.proofChoices.first { $0.code == proof.proofType }?.label ?? "증빙 파일"
                                            HStack(spacing: 8) {
                                                DsIcon(.doc, size: 16, color: DsColor.textSub)
                                                Text(label)
                                                    .dsTypography(DsType.bodyMedium)
                                                    .foregroundStyle(DsColor.text)
                                            }
                                            .padding(12)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, DsSpace.gutter)
                        .padding(.vertical, 20)
                    }
                }
                .dsScrollEdgeEffect(.all)
                .fullScreenCover(isPresented: $showingPhotos) {
                    let urls = photos.compactMap { ExploreFormat.media($0.url) }
                    if !urls.isEmpty {
                        let openIndex = photos.prefix(page).compactMap { ExploreFormat.media($0.url) }.count
                        PhotoViewer(urls: urls, index: min(openIndex, urls.count - 1))
                    }
                }
            } else if let error {
                DsErrorState(message: error, onRetry: { retry += 1 })
                    .padding(.horizontal, DsSpace.gutter)
            } else {
                VStack(spacing: 12) {
                    DsSpinner(size: 28, color: DsColor.point)
                    Text("불러오는 중")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("공간 상세")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let space, let status = ProviderSpaceStatus(rawValue: space.status), status != .hidden {
                    Button("수정") { model.edit(space) }
                }
            }
        }
        .task(id: retry) { await load() }
        .task(id: model.revision) { if space != nil { await load() } }
    }

    @ViewBuilder
    private func heroPager(photos: [SpacePhotoDTO], title: String) -> some View {
        if photos.isEmpty {
            DsImage(url: nil)
                .frame(maxWidth: .infinity)
                .frame(height: 260)
        } else {
            ZStack(alignment: .bottomTrailing) {
                TabView(selection: $page) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        let url = ExploreFormat.media(photo.url)
                        Button {
                            if url != nil { showingPhotos = true }
                        } label: {
                            DsImage(
                                url: url,
                                contentDescription: "\(title) 사진 \(index + 1)/\(photos.count)"
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(.plain)
                        .tag(index)
                        .accessibilityLabel("현장 사진 \(index + 1) 확대")
                    }
                }
                .frame(height: 260)
                .tabViewStyle(.page(indexDisplayMode: .never))

                Text("\(page + 1) / \(photos.count)")
                    .dsTypography(DsType.captionStrong)
                    .foregroundStyle(DsColor.onMedia)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(DsColor.shade, in: Capsule())
                    .padding(12)
            }
        }
    }

    private func detailBlock<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func tagPill(_ text: String) -> some View {
        Text(text)
            .dsTypography(DsType.label)
            .foregroundStyle(DsColor.text)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(DsColor.surface, in: Capsule())
    }

    private func load() async {
        do {
            async let detailCall = model.api.send(Endpoints.providerSpace(spaceId: id))
            async let optionsCall = try? model.api.send(Endpoints.options())
            let result = try await detailCall
            let loadedOptions = await optionsCall
            try Task.checkCancellation()
            space = result
            if let loadedOptions { options = loadedOptions }
            error = nil
        } catch {
            if !Task.isCancelled { self.error = ProviderRules.message(error) }
        }
    }
}

struct ProviderSpacePhotoStrip: View {
    let photos: [SpacePhotoDTO]
    @State private var image: URL?

    var body: some View {
        if !photos.isEmpty {
            ScrollView(.horizontal) {
                HStack {
                    ForEach(photos, id: \.id) { photo in
                        Button { image = ExploreFormat.media(photo.url) } label: {
                            ExplorePhoto(url: ExploreFormat.media(photo.url)).frame(width: 124, height: 90)
                                .clipShape(.rect(cornerRadius: 8))
                        }.buttonStyle(.plain).accessibilityLabel("현장 사진")
                    }
                }
            }
            .fullScreenCover(isPresented: Binding(get: { image != nil }, set: { if !$0 { image = nil } })) {
                if let image {
                    let urls = photos.compactMap { ExploreFormat.media($0.url) }
                    PhotoViewer(urls: urls, index: urls.firstIndex(of: image) ?? 0)
                }
            }
        }
    }
}
