import SwiftUI

@MainActor @Observable
final class ExploreChatModel {
    let api: ExploreAPI
    let reference: ExploreChatReference
    let providerMode: Bool
    var room: ConversationDTO?
    var application: ApplicationDTO?
    var messages: [MessageDTO] = []
    var negotiable = false
    var error: String?
    private var lastRead: Int64 = 0
    // A locally sent message can arrive before earlier incoming messages have been polled.
    private var lastFetched: Int64?
    private var revision = 0
    func invalidatePoll() { revision += 1 }
    private var checkedApplications = false
    private var checkedSpace = false
    private var linkedApplication: Int64?
    init(api: ExploreAPI, reference: ExploreChatReference, providerMode: Bool = false) {
        self.api = api
        self.reference = reference
        self.providerMode = providerMode
    }

    func open() async throws {
        guard room == nil else { return }
        let result: ConversationDTO
        switch reference {
        case .space(let id): result = try await api.send(Endpoints.openConversation(spaceId: id))
        case .application(let id):
            result = try await api.send(Endpoints.openApplicationConversation(id: id))
            linkedApplication = id
        case .conversation(let id): result = try await api.send(Endpoints.conversation(id: id))
        }
        try Task.checkCancellation()
        room = result
        lastRead = result.myLastReadMessageId ?? 0
    }
    func refresh() async throws {
        guard let room else { return }
        let ticket = revision
        let after = lastFetched
        async let metadata = api.send(Endpoints.conversation(id: room.id))
        let received = try await api.send(Endpoints.messages(id: room.id, after: after))
        let fresh = try await metadata
        try Task.checkCancellation()
        guard ticket == revision else { return }
        self.room = fresh
        merge(received)
        if let latest = received.map(\.id).max() { lastFetched = max(lastFetched ?? 0, latest) }
        if let latest = lastFetched, latest > max(lastRead, fresh.myLastReadMessageId ?? 0) {
            _ = try await api.send(Endpoints.markRead(id: room.id, body: ReadRequest(lastMessageId: latest)))
            lastRead = latest
        }
        guard ticket == revision, !providerMode else { return }
        if linkedApplication == nil && !checkedApplications {
            let mine = try await api.all(id: \ApplicationSummaryDTO.id) { Endpoints.myApplications(page: $0, size: $1) }
                .filter { $0.spaceId == room.spaceId }
            checkedApplications = true
            linkedApplication = (mine.first { $0.status == "PENDING" } ?? mine.first { $0.status == "APPROVED" })?.id
        }
        if let id = linkedApplication {
            let detail = try await api.send(Endpoints.application(id: id))
            guard ticket == revision else { return }
            application = detail
        }
        guard !checkedSpace else { return }
        let space = try await api.send(Endpoints.space(id: room.spaceId))
        guard ticket == revision else { return }
        checkedSpace = true
        negotiable = space.priceNegotiable
    }
    func merge(_ additions: [MessageDTO]) {
        var seen = Set(messages.map(\.id))
        messages += additions.filter { seen.insert($0.id).inserted }
        messages.sort { $0.id < $1.id }
    }
    func send(_ text: String) async throws {
        guard let room, !room.blockedByMe, !text.trimmed.isEmpty, text.utf16.count <= 1000 else { return }
        let added = try await api.send(Endpoints.sendMessage(id: room.id, body: MessageRequest(content: text.trimmed)))
        merge([added])
    }
    func propose(_ price: String, note: String) async throws {
        guard let application, room?.blockedByMe == false, negotiable else { throw ExploreFailure("먼저 이용 신청을 해 주세요.") }
        guard let amount = Int(price), amount > 0, price.count <= 9, note.utf16.count <= 100 else {
            throw ExploreFailure("제안 금액과 조건을 확인해 주세요")
        }
        self.application = try await api.send(
            Endpoints.offer(
                id: application.id,
                body: PriceOfferRequest(amount: amount, message: note.trimmed.isEmpty ? nil : note.trimmed)))
    }
}

struct ExploreChatRoom: View {
    @Environment(ExploreState.self) private var state
    let reference: ExploreChatReference
    var providerMode = false
    var body: some View {
        ChatRoomBody(model: ExploreChatModel(api: state.api, reference: reference, providerMode: providerMode)).id(reference)
    }
}

private enum ChatSheet: Int, Identifiable {
    case price, report
    var id: Int { rawValue }
}

private struct ChatRoomBody: View {
    @State var model: ExploreChatModel
    @Environment(ExploreState.self) private var state
    @Environment(\.scenePhase) private var phase
    @State private var input = ""
    @State private var amount = ""
    @State private var note = ""
    @State private var busy = false
    @State private var sheet: ChatSheet?
    @State private var confirmBlock = false
    @State private var agreed = false
    @State private var retry = 0
    @State private var offerError: String?
    private struct Poll: Equatable {
        var active: Bool
        var retry: Int
    }
    var body: some View {
        VStack(spacing: 0) {
            if let room = model.room, !model.providerMode {
                Button {
                    state.push(.spaceDetail(room.spaceId))
                } label: {
                    Label(room.spaceTitle, systemImage: "storefront").frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12).background(DsColor.surface)
            }
            if let app = model.application, app.awaitingMyAnswer, let price = app.pendingOfferAmount {
                VStack(alignment: .leading) {
                    Text("최종 합의안 · \(ExploreFormat.won(price))").font(.headline)
                    if let condition = app.offers.last(where: { $0.proposerSide == "PROVIDER" })?.message {
                        Text(condition)
                    }
                    Button("제안 동의하고 신청서 고치기") { accept(app.id) }.disabled(busy || model.room?.blockedByMe == true)
                }.padding().frame(maxWidth: .infinity, alignment: .leading).background(DsColor.pointTint)
            }
            if let error = model.error {
                HStack {
                    Text(error).font(.caption)
                    Button("다시 시도") { retry += 1 }
                }.padding(6)
            } else if model.room == nil {
                ProgressView().padding()
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(model.messages, id: \.id) { msg in
                            VStack(alignment: msg.mine ? .trailing : .leading, spacing: 3) {
                                Text(msg.content).padding(10).background(
                                    msg.mine ? DsColor.pointTint : DsColor.surface,
                                    in: RoundedRectangle(cornerRadius: 14))
                                HStack {
                                    if msg.mine && msg.id <= (model.room?.counterpartLastReadMessageId ?? 0) {
                                        Text("읽음")
                                    }
                                    Text(String((msg.createdAt ?? "").dropFirst(11).prefix(5)))
                                }.font(.caption2).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: msg.mine ? .trailing : .leading).id(msg.id)
                        }
                    }.padding()
                }.onChange(of: model.messages.last?.id) { _, id in if let id { proxy.scrollTo(id, anchor: .bottom) } }
            }
            if model.room?.blockedByMe == true {
                Text("차단한 사용자예요").padding()
            } else {
                HStack {
                    if !model.providerMode {
                        Button {
                            amount = ""
                            note = ""
                            offerError = nil
                            sheet = .price
                        } label: {
                            Image(systemName: "plus")
                        }.accessibilityLabel("가격 제안").disabled(!model.negotiable)
                    }
                    TextField("메시지", text: $input.limited(1000), axis: .vertical).lineLimit(1...4)
                    Button("전송") { send() }.disabled(input.trimmed.isEmpty)
                }.padding().disabled(busy || model.room == nil)
            }
        }.navigationTitle(model.room?.counterpart?.name ?? "채팅").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Menu {
                    Button("사용자 신고") { sheet = .report }
                    Button("사용자 차단", role: .destructive) { confirmBlock = true }.disabled(
                        model.room?.blockedByMe == true)
                } label: {
                    Label("대화 메뉴", systemImage: "ellipsis")
                }.disabled(busy || model.room?.counterpart == nil)
            }
            .confirmationDialog("이 사용자를 차단할까요?", isPresented: $confirmBlock, titleVisibility: .visible) {
                Button("차단", role: .destructive) { block() }
            }
            .sheet(item: $sheet) { item in
                switch item {
                case .report:
                    if let id = model.room?.counterpart?.id { ExploreReport(target: "MEMBER", id: id) }
                case .price:
                    NavigationStack {
                        Form {
                            TextField("제안 금액 (원)", text: $amount.limited(9, digits: true)).keyboardType(.numberPad)
                            TextField("조건 (100자)", text: $note.limited(100), axis: .vertical)
                            if let offerError { Text(offerError).foregroundStyle(.red) }
                            Button("제안 보내기") { propose() }.disabled((Int(amount) ?? 0) < 1)
                        }.disabled(busy).navigationTitle("가격 제안")
                            .toolbar { Button("닫기") { sheet = nil }.disabled(busy) }
                    }.presentationDetents([.medium]).interactiveDismissDisabled(busy)
                }
            }
            .fullScreenCover(isPresented: $agreed) {
                ExploreDoneView(
                    kind: .agreement, summary: ExploreFormat.won(model.application?.totalPrice ?? 0),
                    backToChat: { agreed = false }
                ) {
                    agreed = false
                    if let id = model.application?.id { state.push(.application(id)) }
                }
            }
            .task(id: Poll(active: phase == .active, retry: retry)) {
                guard phase == .active else { return }
                do { try await model.open() } catch {
                    if !Task.isCancelled { model.error = error.localizedDescription }
                    return
                }
                while !Task.isCancelled {
                    if !busy {
                        do {
                            try await model.refresh()
                            model.error = nil
                        } catch { if !Task.isCancelled { model.error = error.localizedDescription } }
                    }
                    do { try await Task.sleep(for: .seconds(5)) } catch { return }
                }
            }
    }
    private func send() {
        model.invalidatePoll()
        busy = true
        Task {
            defer { busy = false }
            do {
                try await model.send(input)
                input = ""
            } catch { state.show(error.localizedDescription) }
        }
    }
    private func block() {
        guard let id = model.room?.counterpart?.id else { return }
        model.invalidatePoll()
        busy = true
        Task {
            defer { busy = false }
            do {
                _ = try await state.api.send(Endpoints.block(memberId: id))
                model.room?.blockedByMe = true
                state.show("사용자를 차단했어요")
            } catch { state.show(error.localizedDescription) }
        }
    }
    private func accept(_ id: Int64) {
        model.invalidatePoll()
        busy = true
        Task {
            defer { busy = false }
            do {
                model.application = try await state.api.send(Endpoints.acceptOffer(id: id))
                agreed = true
            } catch { state.show(error.localizedDescription) }
        }
    }
    private func propose() {
        model.invalidatePoll()
        busy = true
        Task {
            defer { busy = false }
            do {
                try await model.propose(amount, note: note)
                sheet = nil
                state.show("가격을 제안했어요")
            } catch { offerError = error.localizedDescription }
        }
    }
}
