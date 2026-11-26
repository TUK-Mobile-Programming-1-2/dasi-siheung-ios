import SwiftUI

struct ApplyFlow: View {
    @Environment(ExploreState.self) private var state
    let spaceID: Int64
    var body: some View {
        RemoteExploreContent(load: {
            do {
                let space = try await state.api.send(Endpoints.space(id: spaceID))
                guard space.isOpen else { throw ExploreFailure("현재 신청을 받을 수 없는 공간이에요.") }
                return space
            } catch let error as APIError where [403, 404].contains(error.status ?? 0) && error.body?.code != nil {
                throw ExploreFailure("공개가 중단되었거나 없는 공간이에요.")
            }
        }) { space in ApplicationEditor(space: space) }
        .navigationTitle("이용 신청").navigationBarTitleDisplayMode(.inline)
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
    var body: some View {
        Form {
            Section {
                Text(space.title).font(.headline)
                Text(["이용 기간과 인원", "활동 계획", "신청 내용 확인"][step - 1]).font(.title2.bold())
            } header: {
                Text("이용 신청 \(step)/3")
            }
            switch step {
            case 1:
                Button(draft.period?.applyLabel ?? "이용 기간 선택") { sheet = .dates }
                if !validPeriod { Text("예약 가능한 날짜를 선택해 주세요 (최대 30일)").font(.caption) }
                Button("동시 이용 인원 \(draft.people)명") { sheet = .people }
            case 2: fields
            default: summary
            }
            if let submitError { Text(submitError).foregroundStyle(.red) }
            Button(step == 3 ? (sending ? "신청서를 보내는 중" : (submitError == nil ? "신청하기" : "다시 보내기")) : "다음") {
                if step == 1 {
                    if validPeriod { step = 2 }
                } else if step == 2 {
                    showErrors = true
                    if errors.isEmpty {
                        step = 3
                        submitError = nil
                    }
                } else {
                    sending = true
                    Task { await submit() }
                }
            }.disabled((step == 1 && !validPeriod) || sending)
        }
        .disabled(sending)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(step == 1 ? "닫기" : "이전") {
                    if step == 1 {
                        dismiss()
                    } else {
                        step -= 1
                        submitError = nil
                    }
                }.disabled(sending)
            }
            ToolbarItem(placement: .primaryAction) { Button("임시저장", action: save).disabled(sending) }
        }
        .onAppear { initialize() }
        .sheet(item: $sheet) { item in
            switch item {
            case .dates:
                ExploreCalendar(period: draft.period, latest: latest, available: space.openDays) { draft.period = $0 }
            case .people: PeopleSheet(draft.people, maxPeople: space.peopleLimit) { draft.people = $0 }
            }
        }
    }
    @ViewBuilder private var fields: some View {
        Section("이용 안내") {
            if let rules = space.rules { Text(rules) }
            Toggle("안내를 확인했어요", isOn: $draft.noticeChecked)
            fieldError("notice")
        }
        Section("활동 계획") {
            Picker("활동 유형", selection: $draft.activity) {
                ForEach(activities, id: \.self) { Text($0.label).tag(Optional($0)) }
            }
            TextField("활동 목적 (40자)", text: $draft.purpose.limited(40))
            fieldError("purpose")
            TextField("예상 방문 인원 (40자)", text: $draft.visitors.limited(40))
            TextField("필요 비품 (100자)", text: $draft.equipment.limited(100))
            TextField("활동 계획서", text: $draft.plan.limited(2000), axis: .vertical).lineLimit(4...12)
            Text("전송할 계획서 \(draft.submittedPlan(negotiable: space.acceptsPrice).utf16.count)/2,000자").font(.caption)
            fieldError("plan")
        }
        if space.acceptsPrice {
            Section("희망 대관료") {
                TextField("기간 전체 금액", text: $draft.price.limited(10, digits: true)).keyboardType(.numberPad)
                fieldError("price")
            }
        }
    }
    @ViewBuilder private func fieldError(_ key: String) -> some View {
        if showErrors, let message = errors[key] { Text(message).font(.caption).foregroundStyle(.red) }
    }
    @ViewBuilder private var summary: some View {
        Section("이용 정보") {
            LabeledContent("기간", value: draft.period?.applyLabel ?? "")
            ForEach(draft.attendanceRows(capacity: space.maxCapacity), id: \.0) { LabeledContent($0.0, value: $0.1) }
            LabeledContent("등록가 합계", value: ExploreFormat.price(space.dailyPrice * (draft.period?.days ?? 1)))
            if space.acceptsPrice, let amount = draft.amount {
                LabeledContent("희망 대관료", value: ExploreFormat.won(amount))
            }
        }
        Section("활동 계획") {
            if let activity = draft.activity { Text(activity.label) }
            Text(draft.purpose).font(.headline)
            Text(draft.plan)
            if !draft.equipment.trimmed.isEmpty { LabeledContent("필요 비품", value: draft.equipment) }
        }
    }
    private var activities: [ExploreActivity] {
        space.activityTypes.isEmpty
            ? ExploreActivity.allCases : space.activityTypes.compactMap(ExploreActivity.init(rawValue:))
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
        } catch { state.show("임시저장 내용을 불러오지 못했어요") }
        draft.people = draft.headcount(capacity: space.maxCapacity)
        if draft.activity.map(activities.contains) != true { draft.activity = activities.first }
    }
    private func save() {
        guard state.router.session == state.api.owner, let member = state.api.owner.identity?.memberID else { return }
        do {
            try store.save(draft, member: member, space: space.id)
            state.show("신청서를 임시저장했어요")
        } catch { state.show(error.localizedDescription) }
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
