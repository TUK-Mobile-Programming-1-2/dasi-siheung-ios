import SwiftUI

@MainActor @Observable
final class ExploreChatModel {
    static let pageSize = 50

    let api: ExploreAPI
    let reference: ExploreChatReference
    let providerMode: Bool
    let tracksVisibility: Bool
    var room: ConversationDTO?
    var application: ApplicationDTO?
    var messages: [MessageDTO] = []
    var negotiable = false
    var error: String?
    private(set) var hasOlder = false
    private(set) var loadingOlder = false
    private(set) var olderFailed = false
    // A locally sent message can arrive before earlier incoming messages have been polled.
    private(set) var lastSentMessageID: Int64?
    private(set) var acknowledgedMessageID: Int64 = 0
    private var lastFetched: Int64?
    private var lastIncomingFetched: Int64?
    private var visibleIncomingID: Int64?
    private var readLocked = false
    private var readWaiters: [CheckedContinuation<Void, Never>] = []
    private var revision = 0
    func invalidatePoll() { revision += 1 }
    private var checkedApplications = false
    private var checkedSpace = false
    private var linkedApplication: Int64?

    init(
        api: ExploreAPI,
        reference: ExploreChatReference,
        providerMode: Bool = false,
        tracksVisibility: Bool = false
    ) {
        self.api = api
        self.reference = reference
        self.providerMode = providerMode
        self.tracksVisibility = tracksVisibility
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
        acknowledgedMessageID = result.myLastReadMessageId ?? 0
    }

    func refresh() async throws {
        guard let room else { return }
        let ticket = revision
        let after = lastFetched
        async let metadata = api.send(Endpoints.conversation(id: room.id))
        let endpoint = after == nil
            ? Endpoints.messages(id: room.id, after: nil, size: Self.pageSize)
            : Endpoints.messages(id: room.id, after: after)
        let received = try await api.send(endpoint)
        let fresh = try await metadata
        try Task.checkCancellation()
        guard ticket == revision else { return }
        self.room = fresh
        merge(received)
        if after == nil {
            hasOlder = received.count >= Self.pageSize
            olderFailed = false
        }
        if let latest = received.map(\.id).max() {
            lastFetched = max(lastFetched ?? 0, latest)
        }
        if let latestIncoming = received.filter({ !$0.mine }).map(\.id).max() {
            lastIncomingFetched = max(lastIncomingFetched ?? 0, latestIncoming)
        }
        acknowledgedMessageID = max(acknowledgedMessageID, fresh.myLastReadMessageId ?? 0)

        if !tracksVisibility {
            if let latestIncoming = lastIncomingFetched, latestIncoming > acknowledgedMessageID {
                _ = try await api.send(Endpoints.markRead(id: room.id, body: ReadRequest(lastMessageId: latestIncoming)))
                acknowledgedMessageID = latestIncoming
            }
        }

        if ticket == revision && !providerMode {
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
            if !checkedSpace {
                let space = try await api.send(Endpoints.space(id: room.spaceId))
                guard ticket == revision else { return }
                checkedSpace = true
                negotiable = space.priceNegotiable
            }
        }

        if tracksVisibility && ticket == revision {
            await acknowledgeVisibleMessages()
        }
    }

    func loadOlder(auto: Bool = false) async {
        guard let room, !loadingOlder, hasOlder else { return }
        if auto && olderFailed { return }
        guard let firstID = messages.first?.id, firstID > 0 else { return }
        let ticket = revision
        olderFailed = false
        loadingOlder = true
        error = nil
        defer { loadingOlder = false }
        do {
            let older = try await api.send(Endpoints.messages(id: room.id, before: firstID, size: Self.pageSize))
            try Task.checkCancellation()
            guard ticket == revision else { return }
            let beforeCount = messages.count
            merge(older)
            let addedCount = messages.count - beforeCount
            hasOlder = older.count >= Self.pageSize && addedCount > 0
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, ticket == revision else { return }
            olderFailed = true
            self.error = "이전 메시지를 불러오지 못했어요. 다시 시도해 주세요."
        }
    }

    func visibleMessagesChanged(lastID: Int64?) async {
        if let lastID,
           lastID > 0,
           messages.contains(where: { !$0.mine && $0.id == lastID }) {
            visibleIncomingID = lastID
        } else {
            visibleIncomingID = nil
        }
        if lastID != nil {
            await acknowledgeVisibleMessages()
        }
    }

    private func acknowledgeVisibleMessages() async {
        await withReadLock {
            guard !Task.isCancelled, let room else { return }
            let watermark = max(acknowledgedMessageID, room.myLastReadMessageId ?? 0)
            guard let id = visibleIncomingID, id > watermark else { return }
            do {
                _ = try await api.send(Endpoints.markRead(id: room.id, body: ReadRequest(lastMessageId: id)))
                acknowledgedMessageID = max(acknowledgedMessageID, id)
            } catch {
                // Keep watermark pending; next visibility sync or poll retries.
            }
        }
    }

    private func withReadLock(_ operation: () async -> Void) async {
        if readLocked {
            await withCheckedContinuation { continuation in
                readWaiters.append(continuation)
            }
        }
        readLocked = true
        defer {
            if let next = readWaiters.first {
                readWaiters.removeFirst()
                next.resume()
            } else {
                readLocked = false
            }
        }
        await operation()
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
        lastSentMessageID = added.id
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
        ChatRoomBody(
            model: ExploreChatModel(
                api: state.api,
                reference: reference,
                providerMode: providerMode,
                tracksVisibility: true
            )
        )
        .id(reference)
    }
}

private enum ChatSheet: Int, Identifiable {
    case menu, price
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
    @State private var isRoomVisible = false
    @State private var visibleMessageIDs: Set<Int64> = []
    @State private var visibilityTask: Task<Void, Never>?

    private struct Poll: Equatable {
        var active: Bool
        var retry: Int
    }

    private var isRoomActive: Bool {
        isRoomVisible && phase == .active
    }

    var body: some View {
        VStack(spacing: 0) {
            if let room = model.room, room.spaceId > 0 {
                DsChatSpaceBanner(
                    title: room.spaceTitle.isEmpty ? "공간" : room.spaceTitle,
                    thumbnailURL: ExploreFormat.media(room.spaceThumbnailUrl),
                    onClick: model.providerMode ? nil : { state.push(.spaceDetail(room.spaceId)) }
                )
            }

            if let app = model.application, app.awaitingMyAnswer, let price = app.pendingOfferAmount {
                agreementBand(price: price, app: app)
            }

            messageArea

            composerSection
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .navigationTitle(model.room?.counterpart?.name ?? "채팅")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            Button {
                sheet = .menu
            } label: {
                DsIcon(.more, size: 22, color: DsColor.text)
            }
            .accessibilityLabel("대화 메뉴")
            .disabled(busy || model.room?.counterpart == nil)
        }
        .overlay {
            if confirmBlock {
                DsDialog(
                    title: "이 사용자를 차단할까요?",
                    message: "서로 메시지를 보낼 수 없고 상대의 게시글이 보이지 않아요. 설정 > 차단한 사용자에서 풀 수 있어요.",
                    confirmLabel: "차단하기",
                    destructive: true,
                    onConfirm: {
                        confirmBlock = false
                        block()
                    },
                    onDismiss: { confirmBlock = false }
                )
            }
        }
        .sheet(item: $sheet) { item in
            switch item {
            case .menu:
                DsBottomSheet {
                    VStack(spacing: 4) {
                        Button {
                            sheet = nil
                            if let counterpart = model.room?.counterpart {
                                state.push(.report(CommonReportTarget(
                                    kind: CommonReportKinds.user,
                                    id: String(counterpart.id),
                                    title: counterpart.name.trimmed.isEmpty ? "사용자" : counterpart.name
                                )))
                            } else {
                                state.show("신고할 대상을 확인하지 못했어요. 잠시 뒤 다시 시도해 주세요", tone: .error)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                DsIcon(.flag, size: 20, color: DsColor.text)
                                Text("신고하기")
                                    .dsTypography(DsType.bodyStrong)
                                    .foregroundStyle(DsColor.text)
                                Spacer()
                            }
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(DsPressButtonStyle())

                        Button {
                            sheet = nil
                            confirmBlock = true
                        } label: {
                            HStack(spacing: 12) {
                                DsIcon(.block, size: 20, color: DsColor.danger)
                                Text("차단하기")
                                    .dsTypography(DsType.bodyStrong)
                                    .foregroundStyle(DsColor.danger)
                                Spacer()
                            }
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(DsPressButtonStyle())
                        .disabled(model.room?.blockedByMe == true)

                        Spacer().frame(height: 8)

                        DsButton("닫기", style: .secondary) {
                            sheet = nil
                        }
                    }
                }
                .tint(DsColor.text)
            case .price:
                DsBottomSheet(title: "가격 제안") {
                    VStack(alignment: .leading, spacing: 12) {
                        let formattedAmount = DsWonFormatter.format(amount)
                        DsInputField(
                            text: $amount.limited(9, digits: true),
                            label: model.application.map { "제안 금액 (\($0.days)일 전체)" } ?? "제안 금액 (원)",
                            placeholder: "금액을 적어 주세요",
                            helper: formattedAmount.isEmpty ? nil : formattedAmount,
                            keyboardType: .numberPad
                        )
                        DsInputField(
                            text: $note.limited(100),
                            label: "포함 조건",
                            placeholder: "예: 빔 프로젝터 무료 사용, 퇴실 시 원상복구 사진",
                            helper: "\(note.utf16.count) / 100",
                            singleLine: false,
                            minHeight: 80
                        )
                        if let app = model.application,
                           let s = ExploreDate.parse(app.startDate),
                           let e = ExploreDate.parse(app.endDate) {
                            DsKeyValueRow(label: "이용 기간", value: RentalPeriod(start: s, end: e).applyLabel)
                        }
                        Text("창작자가 동의하면 신청서의 금액과 조건이 바로 바뀌어요.")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                        if let offerError {
                            Text(offerError)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.danger)
                        }
                        DsPrimaryButton(
                            "제안 보내기",
                            enabled: (Int(amount) ?? 0) >= 1,
                            loading: busy
                        ) {
                            propose()
                        }
                    }
                    .disabled(busy)
                }
                .tint(DsColor.text)
                .interactiveDismissDisabled(busy)
            }
        }
        .fullScreenCover(isPresented: $agreed) {
            let agreedPrice = ExploreFormat.won(model.application?.totalPrice ?? 0)
            let lastCondition = model.application?.offers.last(where: { $0.acceptedAt != nil || $0.proposerSide == "PROVIDER" })?.message?.trimmed
            let summary = lastCondition.map { !$0.isEmpty ? "\(agreedPrice) · \($0)" : agreedPrice } ?? agreedPrice
            ExploreDoneView(
                kind: .agreement,
                summary: summary,
                backToChat: { agreed = false }
            ) {
                agreed = false
                if let id = model.application?.id { state.push(.application(id)) }
            }
        }
        .onAppear {
            isRoomVisible = true
            scheduleVisibilitySync()
        }
        .onDisappear {
            isRoomVisible = false
            visibilityTask?.cancel()
            Task {
                await model.visibleMessagesChanged(lastID: nil)
            }
        }
        .task(id: Poll(active: phase == .active, retry: retry)) {
            guard phase == .active else {
                visibilityTask?.cancel()
                await model.visibleMessagesChanged(lastID: nil)
                return
            }
            scheduleVisibilitySync()
            do { try await model.open() } catch {
                if !Task.isCancelled { model.error = error.localizedDescription }
                return
            }
            while !Task.isCancelled {
                if !busy {
                    do {
                        try await model.refresh()
                        if !model.olderFailed {
                            model.error = nil
                        }
                    } catch { if !Task.isCancelled { model.error = error.localizedDescription } }
                }
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
            }
        }
    }

    @ViewBuilder
    private var messageArea: some View {
        if model.room == nil {
            if let error = model.error {
                DsErrorState(
                    message: error,
                    title: "대화를 불러오지 못했어요",
                    onRetry: { retry += 1 }
                )
                .padding(DsSpace.gutter)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                DsChatSkeleton()
            }
        } else if model.messages.isEmpty {
            VStack {
                Spacer()
                Text("대화를 시작해 보세요")
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                if let error = model.error, !model.olderFailed {
                    HStack(spacing: DsSpace.sm) {
                        Text(error)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("다시 시도") { retry += 1 }
                            .dsTypography(DsType.captionBold)
                            .foregroundStyle(DsColor.text)
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.vertical, 8)
                    .background(DsColor.surface)
                }

                ChatMessageScrollView(latestID: model.messages.last?.id, sentID: model.lastSentMessageID) {
                    LazyVStack(spacing: 12) {
                        if model.hasOlder {
                            olderMessagesLoader
                        }

                        ForEach(Array(model.messages.enumerated()), id: \.element.id) { index, msg in
                            let dateLabel = CommonFormatters.dayLabel(msg.createdAt ?? "")
                            let previousDate = index > 0
                                ? CommonFormatters.dayLabel(model.messages[index - 1].createdAt ?? "")
                                : ""
                            if !dateLabel.isEmpty && (index == 0 || previousDate != dateLabel) {
                                DsChatDateDivider(dateLabel)
                            }
                            DsChatBubble(
                                mine: msg.mine,
                                text: msg.content,
                                time: CommonFormatters.clockTime(msg.createdAt ?? ""),
                                read: msg.mine && msg.id <= (model.room?.counterpartLastReadMessageId ?? 0),
                                hideBlankTime: true
                            )
                            .id(msg.id)
                            .onAppear {
                                if !msg.mine {
                                    visibleMessageIDs.insert(msg.id)
                                    scheduleVisibilitySync()
                                }
                            }
                            .onDisappear {
                                if !msg.mine {
                                    visibleMessageIDs.remove(msg.id)
                                    scheduleVisibilitySync()
                                }
                            }
                        }
                    }
                    .padding(DsSpace.gutter)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var olderMessagesLoader: some View {
        let label: String = {
            if model.loadingOlder { return "이전 메시지를 불러오는 중…" }
            if model.olderFailed { return "이전 메시지를 불러오지 못했어요 · 다시 시도" }
            return "이전 메시지 더 보기"
        }()

        return Button {
            guard !model.loadingOlder else { return }
            Task { await model.loadOlder(auto: false) }
        } label: {
            Text(label)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .disabled(model.loadingOlder)
        .onAppear {
            Task { await model.loadOlder(auto: true) }
        }
    }

    private func agreementBand(price: Int, app: ApplicationDTO) -> some View {
        let condition = app.offers.last(where: { $0.proposerSide == "PROVIDER" })?.message?.trimmed
        return VStack(alignment: .leading, spacing: DsSpace.sm) {
            HStack(spacing: DsSpace.sm) {
                DsIcon(.tag, size: 18, color: DsColor.pointText)
                Text("최종 합의안 · \(ExploreFormat.won(price))")
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
            }
            Text((condition?.isEmpty == false ? condition! : "제공자가 가격을 제안했어요."))
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            DsPrimaryButton(
                "제안 동의하고 신청서 고치기",
                enabled: !busy && model.room?.blockedByMe != true
            ) {
                accept(app.id)
            }
        }
        .padding(.horizontal, DsSpace.gutter)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DsColor.pointTint)
    }

    @ViewBuilder
    private var composerSection: some View {
        DsDivider()
        if model.room?.blockedByMe == true {
            Text("차단하여 메시지를 주고받을 수 없어요")
                .dsTypography(DsType.captionStrong)
                .foregroundStyle(DsColor.textSub)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 18)
                .background(DsColor.surface)
        } else {
            let canSend = !input.trimmed.isEmpty && !busy && model.room != nil
            HStack(alignment: .bottom, spacing: DsSpace.sm) {
                if !model.providerMode && model.negotiable {
                    Button {
                        if let seed = model.application?.pendingOfferAmount ?? model.application?.totalPrice, seed > 0 {
                            amount = String(seed)
                        } else {
                            amount = ""
                        }
                        note = ""
                        offerError = nil
                        sheet = .price
                    } label: {
                        DsIcon(.plus, size: 22, color: DsColor.text)
                            .frame(width: 44, height: 48)
                            .background(DsColor.surface, in: Circle())
                    }
                    .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                    .accessibilityLabel("가격 제안")
                    .disabled(busy || model.room == nil)
                }

                TextField(
                    "",
                    text: $input.limited(1000),
                    prompt: Text("메시지 입력")
                        .foregroundColor(DsColor.textSub),
                    axis: .vertical
                )
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.text)
                .tint(DsColor.text)
                .lineLimit(1...4)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 24))
                .accessibilityLabel("메시지 입력")
                .disabled(busy || model.room == nil)

                Button {
                    send()
                } label: {
                    DsIcon(.send, size: 20, color: DsColor.onPoint)
                        .frame(width: 48, height: 48)
                        .background(
                            canSend ? DsColor.point : DsColor.point.opacity(0.4),
                            in: Circle()
                        )
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                .disabled(!canSend)
                .accessibilityLabel("보내기")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(DsColor.bg)
        }
    }

    private func scheduleVisibilitySync() {
        visibilityTask?.cancel()
        guard isRoomActive else { return }
        visibilityTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, isRoomActive else { return }
            await model.visibleMessagesChanged(lastID: visibleMessageIDs.max())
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
