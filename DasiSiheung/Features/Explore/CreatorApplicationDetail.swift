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
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 52)).foregroundStyle(.green)
            Text(kind.rawValue).font(.title2.bold())
            switch kind {
            case .agreement: Text("\(summary)으로 신청서를 고쳤어요. 제공자가 승인하면 확정돼요.")
            case .application: Text("마음이 바뀌면 같은 공간에 다시 신청할 수 있어요.")
            case .reservation: Text("무료 취소로 처리했어요. 해당 날짜는 다시 예약할 수 있어요.")
            }
            Button(kind == .agreement ? "신청 상세 보기" : "내 신청 내역으로", action: finish).buttonStyle(.borderedProminent)
            if let backToChat { Button("대화로 돌아가기", action: backToChat) }
        }.padding()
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
        }.navigationTitle("신청 상세").navigationBarTitleDisplayMode(.inline)
    }
}

private struct ApplicationStatusBody: View {
    @Environment(ExploreState.self) private var state
    @State var application: ApplicationDTO
    @State private var action: OfferAction?
    @State private var done: ExploreDone?
    @State private var pendingDone: ExploreDone?
    @State private var sending = false
    @State private var amount = ""
    @State private var note = ""
    @State private var error: String?
    private var stage: ApplicationStage { application.stage() }
    private var dateText: String { "\(application.startDate) ~ \(application.endDate)" }
    private var detail: String {
        switch stage {
        case .reviewing: return application.awaitingMyAnswer ? "제공자가 가격을 제안했어요" : "제공자가 신청서를 검토하고 있어요"
        case .confirmed: return "이용 일정이 확정됐어요"
        case .completed: return "공간 이용을 마쳤어요"
        case .autoClosed: return "겹치는 기간에 다른 신청이 승인되어 자동 마감됐어요"
        case .rejected: return "제공자가 신청을 거절했어요"
        case .canceled: return "취소된 신청이에요"
        }
    }
    var body: some View {
        List {
            Section(stage.rawValue) {
                Text(detail).font(.title3.bold())
                if let reason = application.statusReason { Text(reason) }
                if stage == .reviewing || stage == .confirmed || stage == .completed {
                    let step = stage == .reviewing ? 1 : stage == .confirmed ? 2 : 3
                    ProgressView(value: Double(step), total: 3)
                    Text("신청 접수 → 예약 확정 → 이용 완료").font(.caption)
                }
            }
            Section("이용 정보") {
                if let space = application.space {
                    Button(space.title) { state.push(.spaceDetail(space.id)) }
                }
                LabeledContent("활동 목적", value: application.activityTitle)
                LabeledContent("기간", value: dateText)
                LabeledContent("동시 이용 인원", value: "\(application.headcount)명")
                LabeledContent("대관료", value: ExploreFormat.price(application.totalPrice))
                Text(application.plan)
            }
            if !application.offers.isEmpty {
                Section("가격 제안 내역") {
                    ForEach(application.offers, id: \.id) { offer in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(offer.proposerName) · \(ExploreFormat.won(offer.amount))").font(.headline)
                            if let message = offer.message { Text(message) }
                            Text(offer.acceptedAt != nil ? "수락" : (offer.rejectedAt != nil ? "거절" : "제안")).font(
                                .caption)
                            if let reason = offer.rejectionMessage { Text(reason) }
                        }
                    }
                }
            }
            if stage == .rejected || stage == .autoClosed, let space = application.space {
                Button("다른 날짜로 신청") {
                    state.push(.spaceDetail(space.id))
                    state.push(.apply(space.id))
                }
            }
            if [.rejected, .autoClosed, .canceled].contains(stage) {
                Button("다른 공간 찾기") { state.push(.list) }
            }
            if stage == .completed { Button("내 활동 보기") { state.router.creatorTab = .activity } }
            if application.awaitingMyAnswer {
                if let price = application.pendingOfferAmount {
                    LabeledContent("제안 금액", value: ExploreFormat.won(price))
                }
                Button("제안 수락") { select(.accept) }
                Button("제안 거절") { select(.reject) }
            }
            if application.canCounterOffer { Button("다시 제안") { select(.counter) } }
            Button("제공자와 채팅") {
                state.push(
                    .chat(
                        application.conversationId.map(ExploreChatReference.conversation)
                            ?? .application(application.id)))
            }
            if stage == .reviewing || stage == .confirmed {
                Button(stage == .confirmed ? "예약 취소하기" : "신청 취소하기", role: .destructive) {
                    if stage == .confirmed && !application.allowsReservationCancellation() {
                        state.show("제공자와 협의가 필요해요")
                    } else {
                        select(.cancel)
                    }
                }
            }
        }
        .sheet(
            item: $action,
            onDismiss: {
                done = pendingDone
                pendingDone = nil
            }
        ) { choice in
            NavigationStack {
                Form {
                    Text(choice == .cancel ? "취소하면 되돌릴 수 없어요. 계속할까요?" : choice.rawValue).font(.headline)
                    if choice == .counter {
                        TextField("기간 전체 금액", text: $amount.limited(9, digits: true)).keyboardType(.numberPad)
                    }
                    if choice == .counter || choice == .reject {
                        TextField(
                            choice == .reject ? "거절 사유 (선택)" : "제안 내용 (선택)", text: $note.limited(300), axis: .vertical)
                    }
                    if let error { Text(error).foregroundStyle(.red) }
                    Button(sending ? "처리 중" : "확인") {
                        sending = true
                        Task { await perform(choice) }
                    }
                    .disabled(choice == .counter && (Int(amount) ?? 0) <= 0)
                }.disabled(sending)
                    .toolbar { Button("닫기") { action = nil }.disabled(sending) }
            }.presentationDetents([.medium]).interactiveDismissDisabled(sending)
        }
        .fullScreenCover(item: $done) { kind in
            ExploreDoneView(kind: kind, summary: ExploreFormat.won(application.totalPrice)) {
                done = nil
                if kind != .agreement { state.router.creatorTab = .activity }
            }
        }
        .task {
            // Refresh decisions after returning from the conversation.
            do {
                let fresh = try await state.api.send(Endpoints.application(id: application.id))
                try Task.checkCancellation()
                application = fresh
            } catch { if !Task.isCancelled { state.show(error.localizedDescription) } }
        }
    }
    private func select(_ selected: OfferAction) {
        amount = ""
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
                result = .agreement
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
                    action = nil
                    state.show("제공자와 협의가 필요해요")
                    return
                }
                result = stage == .confirmed ? .reservation : .application
                application = try await state.cancel(application)
            }
            pendingDone = result
            action = nil
            if result == nil { state.show(selected == .counter ? "가격을 제안했어요" : "제안을 거절했어요") }
        } catch {
            self.error = error.localizedDescription
            if selected == .cancel { action = nil }
        }
    }
}
