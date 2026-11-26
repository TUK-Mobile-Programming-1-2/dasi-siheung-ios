import SwiftUI

struct ReceivedRequestsView: View {
    @Bindable var model: ProviderModel

    private var scoped: [ApplicationSummaryDTO] {
        model.requests.filter { model.requestSpaceID == nil || $0.spaceId == model.requestSpaceID }
    }

    var body: some View {
        List {
            Section {
                Picker("공간", selection: $model.requestSpaceID) {
                    Text("모든 공간").tag(nil as Int64?)
                    ForEach(model.spaces, id: \.id) { space in
                        Text(space.title ?? "이름 없는 공간").tag(Optional(space.id))
                    }
                    if let id = model.requestSpaceID, !model.spaces.contains(where: { $0.id == id }) {
                        Text("선택한 공간").tag(Optional(id))
                    }
                }
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(ProviderRequestStatus.allCases, id: \.self) { status in
                            Button("\(status.title) \(scoped.filter { $0.status == status.rawValue }.count)") {
                                model.requestStatus = status
                            }
                            .buttonStyle(.bordered)
                            .tint(model.requestStatus == status ? DsColor.point : .secondary)
                            .accessibilityAddTraits(model.requestStatus == status ? .isSelected : [])
                        }
                    }
                }.scrollIndicators(.hidden)
            }
            ProviderListFeedback(model: model)
            let rows = scoped.filter { $0.status == model.requestStatus.rawValue }
            if rows.isEmpty && model.loaded {
                ContentUnavailableView("받은 신청이 없어요", systemImage: "tray")
            }
            ForEach(rows, id: \.id) { row in
                Button { model.push(.review(row.id)) } label: { ProviderRequestRow(row: row) }
                    .buttonStyle(.plain)
            }
        }
        .task { await model.load() }
        .refreshable { await model.load() }
    }
}

struct ProviderRequestRow: View {
    let row: ApplicationSummaryDTO
    var headcount: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(row.activityTitle.isEmpty ? row.spaceTitle : row.activityTitle).font(.headline)
            Text([row.applicantName, row.spaceTitle, headcount.map { "\($0)명" } ?? ""]
                .filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline)
            Text("\(row.startDate) ~ \(row.endDate) · \(ExploreFormat.won(row.totalPrice))")
                .font(.caption).foregroundStyle(.secondary)
            if ["WAITING_PROVIDER", "WAITING_APPLICANT"].contains(row.negotiationStatus) {
                Text("가격 협의 중").font(.caption).foregroundStyle(DsColor.point)
            }
        }.padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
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
            guard target.status == "PENDING" else { return }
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
        guard !workspace.submitting, requestIsCurrent else { return }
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

    @State private var model: ProviderRequestReviewModel
    @State private var decision: Decision?
    @State private var retry = 0

    init(model: ProviderModel, id: Int64) {
        _model = State(initialValue: ProviderRequestReviewModel(workspace: model, id: id))
    }

    var body: some View {
        List {
            if let actionError = model.actionError { Label(actionError, systemImage: "exclamationmark.circle") }
            if let error = model.error {
                Text(error)
                Button("다시 읽기") { retry += 1 }
            }
            if let request = model.request { review(request) }
            else if model.error == nil { ProgressView("신청서를 불러오는 중") }
        }
        .navigationTitle("신청 검토")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(model.workspace.submitting)
        .task(id: retry) { await model.load() }
        .refreshable { if !model.workspace.submitting { await model.load() } }
        .sheet(item: $decision) { decision in
            if let request = model.request {
                ProviderDecisionSheet(title: decision.rawValue, amount: decision == .counter,
                                      noteLimit: decision == .reject ? 500 : ([.counter, .rejectOffer].contains(decision) ? 300 : nil),
                                      required: decision == .reject,
                                      prompt: prompt(decision, request), ceiling: request.listTotalPrice) { amount, note in
                    await submit(decision, id: request.id, amount: amount, note: note)
                }
                .interactiveDismissDisabled(model.workspace.submitting)
            }
        }
    }

    @ViewBuilder private func review(_ request: ApplicationDTO) -> some View {
        Section {
            Text(request.activityTitle.isEmpty ? "공간 이용 신청" : request.activityTitle).font(.title2.bold())
            LabeledContent("신청 상태", value: ProviderRequestStatus(rawValue: request.status)?.title ?? "알 수 없는 상태")
            if let space = request.space { LabeledContent("공간", value: space.title) }
            if let applicant = request.applicant { LabeledContent("신청자", value: applicant.name) }
            LabeledContent("이용 기간", value: "\(request.startDate) ~ \(request.endDate)")
            LabeledContent("이용 인원", value: "\(request.headcount)명")
            LabeledContent("정가 합계", value: ExploreFormat.won(request.listTotalPrice))
            LabeledContent("신청 금액", value: ExploreFormat.won(request.totalPrice))
            if let reason = request.statusReason, !reason.isEmpty { Text(reason).foregroundStyle(.secondary) }
        }
        Section("활동 계획서") {
            Text(request.plan.trimmed.isEmpty ? "등록된 계획서가 없어요" : request.plan)
        }
        Section("가격 제안 내역") {
            if request.offers.isEmpty { Text("가격 제안 내역이 없어요").foregroundStyle(.secondary) }
            ForEach(Array(request.offers.enumerated()), id: \.offset) { _, offer in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(offer.proposerSide == "PROVIDER" ? "제공자" : "신청자") · \(ExploreFormat.won(offer.amount))").font(.headline)
                    if let message = offer.message { Text(message) }
                    if offer.acceptedAt != nil { Text("수락").font(.caption) }
                    if offer.rejectedAt != nil { Text("거절" + (offer.rejectionMessage.map { " · \($0)" } ?? "")).font(.caption) }
                }
            }
            if request.negotiationStatus == "WAITING_APPLICANT" { Text("신청자의 답을 기다리고 있어요") }
            if request.providerAnswersOffer {
                Button("제안 수락") { decision = .acceptOffer }.disabled(!model.requestIsCurrent)
                Button("제안 거절") { decision = .rejectOffer }.disabled(!model.requestIsCurrent)
            }
            if request.providerCanOffer { Button("역제안") { decision = .counter }.disabled(!model.requestIsCurrent) }
        }
        if request.status == "PENDING" {
            Section("승인·거절") {
                if model.blocked { Label("차단한 신청자", systemImage: "person.crop.circle.badge.xmark") }
                ForEach(model.related.filter { $0.status == "PENDING" || $0.status == "APPROVED" }, id: \.id) { other in
                    if let overlap = ProviderRules.overlap(request, other) {
                        Label("\(other.applicantName) · \(overlap)\(other.status == "APPROVED" ? " · 예약 확정" : "")", systemImage: "calendar.badge.exclamationmark")
                    }
                }
                let blocker = ProviderRules.approvalError(request, requests: model.related, blocked: model.blocked)
                if let blocker { Text(blocker).font(.footnote).foregroundStyle(.secondary) }
                else if !model.checksReady { Text("겹치는 신청과 차단 여부를 확인하고 있어요").font(.footnote) }
                Button("승인") { decision = .approve }.disabled(!model.checksReady || blocker != nil)
                Button("거절", role: .destructive) { decision = .reject }.disabled(!model.requestIsCurrent)
            }
        }
        Button { Task { await model.openChat() } } label: { Label("채팅", systemImage: "bubble.left.and.bubble.right") }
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
        guard let request = model.request, request.id == id, request.status == "PENDING" else { return }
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

    var body: some View {
        NavigationStack {
            Form {
                Text(prompt)
                if amount { TextField("제안 금액 (원)", text: $price).keyboardType(.numberPad) }
                if let noteLimit {
                    TextField(required ? "거절 사유" : "한마디 (선택)", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                    Text("\(note.trimmed.utf16.count) / \(noteLimit)").font(.caption).foregroundStyle(.secondary)
                }
                if let error { Text(error).foregroundStyle(.red) }
                Button(title) { submit() }
                if sending { ProgressView() }
            }
            .disabled(sending)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("닫기") { dismiss() }.disabled(sending) }
        }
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
