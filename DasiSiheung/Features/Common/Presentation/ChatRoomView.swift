import SwiftUI

struct ChatRoomView: View {
    let conversationId: String
    let role: AccountRole?
    let onBack: () -> Void
    let onReport: (CommonReportTarget) -> Void
    let onOpenSpace: ((Int64) -> Void)?

    @Environment(\.scenePhase) private var scenePhase

    @State private var viewModel: ChatRoomViewModel
    @State private var toast = DsToastState()
    @State private var showMenuSheet = false
    @State private var showBlockConfirm = false
    @State private var isRoomVisible = false
    @State private var visibleMessageIDs: Set<Int64> = []
    @State private var visibilityTask: Task<Void, Never>?

    init(
        conversationId: String,
        role: AccountRole? = nil,
        service: any ChatServiceProtocol = LiveChatService(),
        onBack: @escaping () -> Void,
        onReport: @escaping (CommonReportTarget) -> Void,
        onOpenSpace: ((Int64) -> Void)? = nil
    ) {
        self.conversationId = conversationId
        self.role = role
        self.onBack = onBack
        self.onReport = onReport
        self.onOpenSpace = onOpenSpace
        _viewModel = State(
            initialValue: ChatRoomViewModel(
                conversationId: conversationId,
                role: role,
                service: service
            )
        )
    }

    private var isRoomActive: Bool {
        isRoomVisible && scenePhase == .active
    }

    var body: some View {
        VStack(spacing: 0) {
            spaceBannerSection

            messageAreaSection

            if case .failed = viewModel.messages {
                EmptyView()
            } else {
                composerSection
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .navigationTitle(viewModel.conversation?.title ?? "1:1 대화")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if viewModel.conversation != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showMenuSheet = true
                    } label: {
                        Image(systemName: "ellipsis")
                    }
                    .accessibilityLabel("대화 메뉴")
                }
            }
        }
        .dsToast(toast, bottomPadding: 84)
        .overlay {
            if showBlockConfirm {
                DsDialog(
                    title: "이 사용자를 차단할까요?",
                    message: "서로 메시지를 보낼 수 없고 상대의 게시글이 보이지 않아요. 설정 > 차단한 사용자에서 풀 수 있어요.",
                    confirmLabel: "차단하기",
                    destructive: true,
                    onConfirm: {
                        showBlockConfirm = false
                        Task {
                            await viewModel.block {
                                toast.show("차단했어요. 이제 메시지를 받지 않아요")
                            }
                        }
                    },
                    onDismiss: { showBlockConfirm = false }
                )
            }
        }
        .sheet(isPresented: $showMenuSheet) {
            DsBottomSheet {
                menuSheetContent
            }
        }
        .onChange(of: viewModel.error) { _, newValue in
            if let newValue {
                toast.show(newValue, tone: .error)
                viewModel.consumeError()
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
                await viewModel.visibleMessagesChanged(lastId: nil)
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else {
                visibilityTask?.cancel()
                await viewModel.visibleMessagesChanged(lastId: nil)
                return
            }
            scheduleVisibilitySync()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Int64(ChatRoomViewModel.pollIntervalSeconds)))
                guard !Task.isCancelled else { break }
                await viewModel.pollNewMessages()
            }
        }
    }

    @ViewBuilder
    private var spaceBannerSection: some View {
        let contextDesc = viewModel.conversation?.context ?? ""
        if let spaceIdRaw = viewModel.conversation?.spaceId {
            let spaceId = Int64(spaceIdRaw)
            let clickAction: (() -> Void)? = {
                guard let onOpenSpace, let spaceId else { return nil }
                return { onOpenSpace(spaceId) }
            }()
            DsChatSpaceBanner(
                title: contextDesc.isEmpty ? "공간" : contextDesc,
                thumbnailURL: viewModel.conversation?.spaceThumbnailURL,
                onClick: clickAction
            )
        } else if !contextDesc.isEmpty {
            Text(contextDesc)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 8)
                .background(DsColor.surface)
            DsDivider()
        }
    }

    @ViewBuilder
    private var messageAreaSection: some View {
        switch viewModel.messages {
        case .pending, .skeleton:
            chatSkeletonList
        case .failed:
            DsErrorState(
                message: "연결 상태를 확인하고 다시 시도해 주세요.",
                title: "대화를 불러오지 못했어요",
                onRetry: { viewModel.reloadAll() }
            )
            .padding(DsSpace.gutter)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded(let messages):
            if messages.isEmpty {
                BoxEmptyMessagesView()
            } else {
                messagesScrollList(messages)
            }
        }
    }

    private func messagesScrollList(_ messages: [CommonChatMessage]) -> some View {
        let counterpartLastRead = viewModel.conversation?.counterpartLastReadMessageId ?? 0
        return ChatMessageScrollView(
            latestID: messages.last?.id,
            sentID: viewModel.lastSentMessageID
        ) {
            LazyVStack(spacing: 12) {
                if viewModel.hasOlder {
                    olderMessagesLoader
                }

                ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                    let previousDate = index > 0 ? messages[index - 1].date : ""
                    if !message.date.isEmpty && (index == 0 || previousDate != message.date) {
                        DsChatDateDivider(message.date)
                    }
                    DsChatBubble(
                        mine: message.mine,
                        text: message.content,
                        time: message.time,
                        read: message.readBy(counterpartLastReadMessageId: counterpartLastRead),
                        hideBlankTime: true
                    )
                    .id(message.id)
                    .onAppear {
                        if !message.mine, let numericId = Int64(message.id) {
                            visibleMessageIDs.insert(numericId)
                            scheduleVisibilitySync()
                        }
                    }
                    .onDisappear {
                        if !message.mine, let numericId = Int64(message.id) {
                            visibleMessageIDs.remove(numericId)
                            scheduleVisibilitySync()
                        }
                    }
                }
            }
            .padding(DsSpace.gutter)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var olderMessagesLoader: some View {
        let label: String = {
            if viewModel.loadingOlder { return "이전 메시지를 불러오는 중…" }
            if viewModel.olderFailed { return "이전 메시지를 불러오지 못했어요 · 다시 시도" }
            return "이전 메시지 더 보기"
        }()

        return Button {
            guard !viewModel.loadingOlder else { return }
            Task { await viewModel.loadOlder(auto: false) }
        } label: {
            Text(label)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .disabled(viewModel.loadingOlder)
        .onAppear {
            Task { await viewModel.loadOlder(auto: true) }
        }
    }

    private var chatSkeletonList: some View {
        DsChatSkeleton()
    }

    @ViewBuilder
    private var composerSection: some View {
        let isBlocked = viewModel.conversation?.blocked == true
        let inputBinding = Binding(
            get: { viewModel.input },
            set: { viewModel.onInput($0) }
        )
        let canSend = !viewModel.input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !viewModel.sending

        DsDivider()
        if isBlocked {
            Text("차단하여 메시지를 주고받을 수 없어요")
                .dsTypography(DsType.captionStrong)
                .foregroundStyle(DsColor.textSub)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 18)
                .background(DsColor.surface)
        } else {
            HStack(alignment: .bottom, spacing: 8) {
                TextField(
                    "",
                    text: inputBinding,
                    prompt: Text("메시지 입력")
                        .foregroundColor(DsColor.textSub),
                    axis: .vertical
                )
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.text)
                .tint(DsColor.point)
                .lineLimit(1...4)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 48)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 24))
                .accessibilityLabel("메시지 입력")

                Button {
                    Task { await viewModel.send() }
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

    private var menuSheetContent: some View {
        VStack(spacing: 0) {
            Button {
                showMenuSheet = false
                if let conv = viewModel.conversation, let memberId = conv.counterpartId {
                    onReport(CommonReportTarget(kind: CommonReportKinds.user, id: memberId, title: conv.title))
                } else {
                    toast.show("신고할 대상을 확인하지 못했어요. 잠시 뒤 다시 시도해 주세요", tone: .error)
                }
            } label: {
                HStack(spacing: 12) {
                    DsIcon(.flag, size: 22, color: DsColor.text)
                    Text("신고하기")
                        .dsTypography(DsType.bodyStrong)
                        .foregroundStyle(DsColor.text)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .padding(.horizontal, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 8))

            Button {
                if viewModel.conversation?.counterpartId != nil {
                    showMenuSheet = false
                    showBlockConfirm = true
                } else {
                    showMenuSheet = false
                    toast.show("차단할 상대를 확인하지 못했어요. 잠시 뒤 다시 시도해 주세요", tone: .error)
                }
            } label: {
                HStack(spacing: 12) {
                    DsIcon(.block, size: 22, color: DsColor.danger)
                    Text("차단하기")
                        .dsTypography(DsType.bodyStrong)
                        .foregroundStyle(DsColor.danger)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .padding(.horizontal, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 8))

            Spacer().frame(height: 12)

            DsButton("닫기", style: .secondary) {
                showMenuSheet = false
            }
        }
        .padding(.bottom, 8)
    }

    private func scheduleVisibilitySync() {
        visibilityTask?.cancel()
        guard isRoomActive else { return }
        visibilityTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled, isRoomActive else { return }
            await viewModel.visibleMessagesChanged(lastId: visibleMessageIDs.max())
        }
    }
}

private struct BoxEmptyMessagesView: View {
    var body: some View {
        VStack {
            Spacer()
            Text("대화를 시작해 보세요")
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.textSub)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
