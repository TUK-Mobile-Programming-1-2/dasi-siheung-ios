import SwiftUI

struct ApplyFlow: View {
    @Environment(ExploreState.self) private var state
    let spaceID: Int64

    var body: some View {
        RemoteExploreContent(load: {
            do {
                let space = try await state.api.send(Endpoints.space(id: spaceID))
                guard space.isOpen else {
                    throw ExploreNotFoundFailure(
                        title: "공간을 찾을 수 없어요",
                        message: "현재 신청을 받을 수 없는 공간이에요."
                    )
                }
                return space
            } catch let error as APIError where [403, 404].contains(error.status ?? 0) && error.body?.code != nil {
                throw ExploreNotFoundFailure(
                    title: "공간을 찾을 수 없어요",
                    message: "삭제되었거나 비공개된 공간이에요."
                )
            }
        }) { space in ApplicationEditor(space: space) }
        .navigationTitle("이용 신청")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

private enum ApplySheet: String, Identifiable {
    case dates, people
    var id: Self { self }
}

private struct ApplicationEditor: View {
    @Environment(ExploreState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State var space: SpaceDetailDTO
    private let store = ApplicationDraftStore()
    @State private var draft = ApplicationDraft()
    @State private var step = 1
    @State private var showErrors = false
    @State private var sending = false
    @State private var submitError: String?
    @State private var initialized = false
    @State private var sheet: ApplySheet?

    private var latest: Date { ExploreDate.calendar.date(byAdding: .month, value: 6, to: ExploreDate.today)! }
    private var errors: [String: String] {
        draft.formErrors(negotiable: space.acceptsPrice, maxTotal: space.dailyPrice * (draft.period?.days ?? 1))
    }
    private var validPeriod: Bool { draft.period?.valid(latest: latest, available: space.openDays) == true }
    private var activities: [ExploreActivity] {
        space.activityTypes.isEmpty
            ? ExploreActivity.allCases : space.activityTypes.compactMap(ExploreActivity.init(rawValue:))
    }

    var body: some View {
        Group {
            if sending {
                sendingScreen
            } else if step == 3, let submitError {
                DsStatusScreen(
                    topTitle: "신청하기",
                    icon: submitError.contains("연결이 끊어졌어요") ? .wifiOff : .info,
                    tone: .negative,
                    title: "신청서를 보내지 못했어요",
                    message: submitError,
                    primaryLabel: "다시 보내기",
                    onPrimary: {
                        self.submitError = nil
                        sending = true
                        Task { await submit() }
                    },
                    onBack: { self.submitError = nil },
                    secondaryLabel: "신청 내용 확인",
                    onSecondary: { self.submitError = nil }
                )
            } else {
                switch step {
                case 1: stepOneScreen
                case 2: stepTwoScreen
                default: stepThreeScreen
                }
            }
        }
        .onAppear { initialize() }
        .sheet(item: $sheet) { item in
            switch item {
            case .dates:
                ExploreCalendar(period: draft.period, latest: latest, available: space.openDays) { draft.period = $0 }
            case .people:
                PeopleSheet(draft.people, maxPeople: space.peopleLimit) { draft.people = $0 }
            }
        }
    }

    private var sendingScreen: some View {
        DsSubScreen(title: "신청하기", scroll: false) {
            VStack(spacing: 0) {
                Spacer()
                ZStack {
                    Circle()
                        .fill(DsColor.pointTint)
                        .frame(width: 80, height: 80)
                    DsSpinner(size: 36, color: DsColor.point, lineWidth: 3)
                }
                Spacer().frame(height: 16)
                Text("신청서를 보내고 있어요")
                    .dsTypography(DsType.title)
                    .foregroundStyle(DsColor.text)
                Spacer().frame(height: 8)
                Text("끝날 때까지 잠시만 기다려 주세요.")
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("신청서를 보내고 있어요")
        }
        .navigationBarBackButtonHidden(true)
    }

    private var stepOneScreen: some View {
        DsSubScreen(
            title: "이용 신청",
            bottomBar: {
                DsButton("다음", enabled: validPeriod) {
                    step = 2
                }
                DsButton("공간 상세로", style: .ghost) {
                    dismiss()
                }
            }
        ) {
            ExploreStepProgress(label: "날짜와 인원", step: 1)
            stepHeader(title: "언제, 몇 명이\n이용하나요?", subtitle: "보내기만 해서는 예약이 확정되지 않아요.")
            spaceBox(caption: "신청 공간", title: space.title)

            Spacer().frame(height: 24)
            Text("이용 희망 기간")
                .dsTypography(DsType.labelBold)
                .foregroundStyle(DsColor.text)
            Spacer().frame(height: 8)

            let dateShape = RoundedRectangle(cornerRadius: DsRadius.sm)
            Button {
                sheet = .dates
            } label: {
                HStack(spacing: DsSpace.sm) {
                    Text(draft.period?.applyLabel ?? "기간을 골라 주세요")
                        .dsTypography(DsType.body)
                        .foregroundStyle(draft.period != nil ? DsColor.text : DsColor.textSub)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    DsIcon(.calendar, size: 20, color: DsColor.textSub)
                }
                .padding(.horizontal, DsSpace.gutter)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .background(DsColor.bg, in: dateShape)
                .overlay {
                    dateShape.strokeBorder(DsColor.point, lineWidth: 1.5)
                }
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
            .accessibilityLabel("이용 희망 기간")
            .accessibilityValue(draft.period?.applyLabel ?? "기간을 골라 주세요")

            Spacer().frame(height: 6)
            Text("회색 날짜는 이미 예약이 확정돼 고를 수 없어요")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)

            if !validPeriod {
                Spacer().frame(height: 4)
                Text("예약 가능한 날짜를 선택해 주세요 (최대 30일)")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(draft.period != nil ? DsColor.danger : DsColor.textSub)
            }

            Spacer().frame(height: 16)
            Text("동시 이용 인원")
                .dsTypography(DsType.labelBold)
                .foregroundStyle(DsColor.text)
            Spacer().frame(height: 8)

            ExplorePeopleStepper(value: $draft.people, max: space.peopleLimit)

            if let capacity = space.maxCapacity, capacity > 0 {
                Spacer().frame(height: 6)
                Text("공간 최대 수용 인원은 \(capacity)명이에요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }

            Spacer().frame(height: 24)
        }
    }

    private var stepTwoScreen: some View {
        let days = draft.period?.days ?? 1
        let total = space.dailyPrice * days
        let planLength = draft.submittedPlan(negotiable: space.acceptsPrice).utf16.count
        let remaining = max(0, 2000 - planLength)
        let planCount = "전송 기준 \(planLength) / 2,000자"
        let planErr = showErrors ? errors["plan"] : nil
        let planHelper = planErr.map { "\($0)\n\(planCount)" } ?? "\(planCount) · \(remaining)자 남음"
        let priceErr = showErrors ? errors["price"] : nil
        let priceHelper = priceErr ?? priceHint(total: total, price: draft.price, days: days)

        return DsSubScreen(
            title: "신청서 작성",
            onBack: {
                step = 1
                submitError = nil
            },
            interceptBack: true,
            actions: {
                Button("임시저장", action: save)
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.textSub)
            },
            bottomBar: {
                DsButton("다음") {
                    showErrors = true
                    if errors.isEmpty {
                        step = 3
                        submitError = nil
                    }
                }
            }
        ) {
            ExploreStepProgress(label: "이용 계획과 가격 제안", step: 2)
            Spacer().frame(height: 20)

            VStack(alignment: .leading, spacing: 8) {
                Text("같은 기간에 여러 신청이 들어올 수 있어요")
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                Text("보내기만 해서는 일정이 잡히지 않아요. 제공자가 승인하면 겹치는 다른 신청은 자동으로 취소돼요.")
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)

                if let rules = space.rules, !rules.trimmed.isEmpty {
                    let ruleShape = RoundedRectangle(cornerRadius: DsRadius.sm)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("이용 안내")
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.textSub)
                        Text(rules)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.text)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(DsColor.surfaceRaised, in: ruleShape)
                    .overlay {
                        ruleShape.strokeBorder(DsColor.line, lineWidth: 1)
                    }
                    .padding(.top, 4)
                }

                DsCheckbox(checked: draft.noticeChecked, label: "안내를 확인했어요", required: true) {
                    draft.noticeChecked = $0
                }

                if showErrors, let noticeError = errors["notice"] {
                    Text(noticeError)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.danger)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))

            Spacer().frame(height: 20)
            spaceBox(
                caption: "신청 공간 · 등록가 \(space.dailyPrice > 0 ? "\(ExploreFormat.won(space.dailyPrice))/일" : "가격 문의")",
                title: space.title
            )

            Spacer().frame(height: 20)
            DsInputField(
                text: .constant(draft.period?.applyLabel ?? ""),
                label: "이용 희망 기간",
                enabled: false
            )

            if !activities.isEmpty {
                Spacer().frame(height: 20)
                Text("허용 활동 유형")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                Spacer().frame(height: 8)
                DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(activities, id: \.self) { activity in
                        DsChip(activity.label, selected: draft.activity == activity) {
                            draft.activity = activity
                        }
                    }
                }
            }

            Spacer().frame(height: 20)
            DsInputField(
                text: $draft.purpose.limited(40),
                label: "활동 분류·목적",
                placeholder: "예: 팝업 판매 · 공예품",
                helper: showErrors ? errors["purpose"] : nil,
                isError: showErrors && errors["purpose"] != nil
            )

            Spacer().frame(height: 20)
            DsInputField(
                text: $draft.visitors.limited(40),
                label: "예상 방문 인원",
                placeholder: "예: 하루 평균 50명",
                helper: showErrors ? errors["visitors"] : nil,
                isError: showErrors && errors["visitors"] != nil
            )

            Spacer().frame(height: 20)
            DsInputField(
                text: $draft.plan.limited(2000),
                label: "활동 계획서",
                placeholder: "어떤 활동을 하는지, 공간을 어떻게 쓰는지 적어 주세요",
                helper: planHelper,
                isError: planErr != nil,
                singleLine: false,
                minHeight: 124
            )

            Spacer().frame(height: 20)
            if space.acceptsPrice {
                DsInputField(
                    text: $draft.price.limited(9, digits: true),
                    label: "희망 대관료 (\(days)일 전체)",
                    placeholder: "금액을 적어 주세요",
                    helper: priceHelper,
                    isError: priceErr != nil,
                    keyboardType: .numberPad
                )
            } else if space.dailyPrice <= 0 && space.priceNegotiable {
                VStack(alignment: .leading, spacing: 4) {
                    Text("등록된 요금이 없는 공간은 가격 제안 없이 신청할 수 있어요")
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                    Text("제공자와 대화로 대관료를 조율할 수 있어요")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("정가로만 신청할 수 있어요")
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                    Text(total > 0 ? "\(days)일 합계 \(ExploreFormat.won(total)) · 제공자가 가격 제안을 받지 않아요" : "제공자가 가격 제안을 받지 않아요")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
            }

            Spacer().frame(height: 20)
            DsInputField(
                text: $draft.equipment.limited(100),
                label: "추가 비품",
                placeholder: "필요한 비품이 없으면 '없음'",
                helper: showErrors ? errors["equipment"] : nil,
                isError: showErrors && errors["equipment"] != nil
            )

            if errors.isEmpty {
                Spacer().frame(height: 20)
                Text("✓ 필수 항목을 모두 입력했어요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.text)
            }

            Spacer().frame(height: 16)
        }
    }

    private var stepThreeScreen: some View {
        let days = draft.period?.days ?? 1
        let priceLabel = space.acceptsPrice
            ? "제안 금액"
            : (space.dailyPrice > 0 ? "신청 금액(정가)" : "신청 금액")
        let priceValue = space.acceptsPrice
            ? (draft.amount.map(ExploreFormat.won) ?? "-")
            : (space.dailyPrice > 0 ? ExploreFormat.won(space.dailyPrice * days) : "가격 문의")

        return DsSubScreen(
            title: "신청 확인",
            onBack: {
                step = 2
                submitError = nil
            },
            interceptBack: true,
            bottomBar: {
                DsButton("신청하기") {
                    sending = true
                    Task { await submit() }
                }
                DsButton("내용 수정", style: .ghost) {
                    step = 2
                    submitError = nil
                }
            }
        ) {
            ExploreStepProgress(label: "최종 확인", step: 3)
            stepHeader(title: "신청 내용을\n확인해 주세요", subtitle: "보낸 뒤에는 제공자가 일정과 가격을 검토해요.")

            VStack(alignment: .leading, spacing: 14) {
                DsKeyValueRow(label: "공간", value: space.title)
                DsKeyValueRow(label: "이용 기간", value: draft.period?.short ?? "")
                ForEach(draft.attendanceRows(capacity: space.maxCapacity), id: \.0) { row in
                    DsKeyValueRow(label: row.0, value: row.1)
                }
                if let activity = draft.activity {
                    DsKeyValueRow(label: "활동 분류", value: activity.label)
                }
                DsKeyValueRow(label: "목적", value: draft.purpose)
                DsKeyValueRow(label: "활동 계획", value: draft.plan)
                DsKeyValueRow(label: "추가 비품", value: draft.equipment.trimmed.isEmpty ? "없음" : draft.equipment)
                DsDivider()
                DsKeyValueRow(label: priceLabel, value: priceValue, strong: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))

            Spacer().frame(height: 20)
            DsInfoNote("겹치는 기간의 다른 신청이 먼저 승인되면 이 신청은 자동으로 취소될 수 있어요.")
            Spacer().frame(height: 24)
        }
    }

    private func stepHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer().frame(height: 24)
            Text(title)
                .dsTypography(DsType.display)
                .foregroundStyle(DsColor.text)
            Spacer().frame(height: 8)
            Text(subtitle)
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.textSub)
            Spacer().frame(height: 24)
        }
    }

    private func spaceBox(caption: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(caption)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Text(title)
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))
    }

    private func priceHint(total: Int, price: String, days: Int) -> String? {
        let formatted = DsWonFormatter.format(price)
        guard !formatted.isEmpty else { return nil }
        guard total > 0, let parsed = Int(price.filter { $0.isASCII && $0.isNumber }) else {
            return formatted
        }
        let diff = total - parsed
        if diff > 0 {
            return "\(formatted) · 등록가 기준 \(days)일 \(ExploreFormat.won(total))보다 \(ExploreFormat.won(diff)) 낮게 제안해요"
        } else if diff < 0 {
            return "\(formatted) · 등록가 기준 \(days)일 \(ExploreFormat.won(total))보다 \(ExploreFormat.won(-diff)) 높게 제안해요"
        } else {
            return "\(formatted) · 등록가 기준 \(days)일 \(ExploreFormat.won(total))과 같아요"
        }
    }

    private func initialize() {
        guard !initialized, let member = state.api.owner.identity?.memberID else { return }
        initialized = true
        do {
            if let saved = try store.load(member: member, space: space.id) {
                draft = saved
            } else {
                draft.period = state.dates.valid(latest: latest, available: space.openDays) ? state.dates : nil
                draft.people = state.people
            }
        } catch { state.show("임시저장 내용을 불러오지 못했어요", tone: .error) }
        draft.people = draft.headcount(capacity: space.maxCapacity)
        if draft.activity.map(activities.contains) != true { draft.activity = activities.first }
    }

    private func save() {
        guard state.router.session == state.api.owner, let member = state.api.owner.identity?.memberID else { return }
        do {
            try store.save(draft, member: member, space: space.id)
            state.show("이 기기에 임시저장했어요")
        } catch { state.show(error.localizedDescription, tone: .error) }
    }

    private func submit() async {
        defer { sending = false }
        do {
            let fresh = try await state.api.send(Endpoints.space(id: space.id))
            space = fresh
            let body = try draft.request(space: fresh)
            let application = try await state.api.send(Endpoints.apply(body: body))
            guard state.router.session == state.api.owner, let member = state.api.owner.identity?.memberID else {
                return
            }
            store.remove(member: member, space: space.id)
            state.finishApplication(application.id, space: space.id)
        } catch { submitError = applyErrorMessage(error) }
    }
}
