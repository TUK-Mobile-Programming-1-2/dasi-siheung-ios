import SwiftUI
import XCTest
@testable import DasiSiheung

@MainActor
final class CommonFeatureTests: XCTestCase {
    private enum StubError: Error {
        case network
        case disk
    }

    private actor AsyncGate {
        private var opened = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        private var entered = false
        private var entryWaiters: [CheckedContinuation<Void, Never>] = []

        func waitUntilEntered() async {
            if entered { return }
            await withCheckedContinuation { entryWaiters.append($0) }
        }

        func awaitGate() async {
            entered = true
            let arrivals = entryWaiters
            entryWaiters.removeAll()
            arrivals.forEach { $0.resume() }

            if opened { return }
            await withCheckedContinuation { waiters.append($0) }
        }

        func open() {
            opened = true
            let pending = waiters
            waiters.removeAll()
            pending.forEach { $0.resume() }
        }
    }

    // MARK: - Stubs

    private final class StubChatService: ChatServiceProtocol, @unchecked Sendable {
        var conversationsHandler: () async throws -> [CommonConversation] = { [] }
        var conversationHandler: (String) async throws -> CommonConversation? = { _ in nil }
        var messagesHandler: (String, Int64?, Int64?, Int?) async throws -> [CommonChatMessage] = { _, _, _, _ in [] }
        var sendMessageHandler: (String, String) async throws -> CommonChatMessage = { convId, content in
            CommonChatMessage(id: "99", conversationId: convId, mine: true, content: content)
        }
        var markReadHandler: (String, Int64) async throws -> Void = { _, _ in }
        var blockHandler: (CommonConversation) async throws -> Void = { _ in }

        func conversations() async throws -> [CommonConversation] { try await conversationsHandler() }
        func conversation(id: String) async throws -> CommonConversation? { try await conversationHandler(id) }
        func messages(conversationId: String, after: Int64?, before: Int64?, size: Int?) async throws -> [CommonChatMessage] {
            try await messagesHandler(conversationId, after, before, size)
        }
        func sendMessage(conversationId: String, content: String) async throws -> CommonChatMessage {
            try await sendMessageHandler(conversationId, content)
        }
        func markRead(conversationId: String, lastMessageId: Int64) async throws {
            try await markReadHandler(conversationId, lastMessageId)
        }
        func block(conversation: CommonConversation) async throws {
            try await blockHandler(conversation)
        }
    }

    private final class StubSupportService: CommonSupportServiceProtocol, @unchecked Sendable {
        var reportReasonsHandler: (String) -> [CommonReportReason] = { CommonReportCatalog.reportReasons(for: $0) }
        var reportHandler: (CommonReportTarget, String, String) async throws -> Void = { _, _, _ in }
        var myReportsHandler: () async throws -> [CommonMyReport] = { [] }
        var blockedUsersHandler: () async throws -> [CommonBlockedUser] = { [] }
        var unblockHandler: (Int64) async throws -> Void = { _ in }
        var noticesHandler: () async throws -> [CommonNotice] = { [] }
        var noticeHandler: (String) async throws -> CommonNotice? = { _ in nil }
        var faqsHandler: () async throws -> [CommonFaq] = { [] }
        var currentMemberIdHandler: () async -> Int64? = { nil }
        var createInquiryHandler: (String, String, Int) async throws -> InquiryReceipt = { _, _, _ in
            InquiryReceipt(id: 1, ownerId: 1)
        }
        var uploadInquiryPhotosHandler: (InquiryReceipt, [Data]) async throws -> Void = { _, _ in }
        var myInquiriesHandler: () async throws -> [InquiryResponse] = { [] }
        var inquiryHandler: (Int64) async throws -> InquiryResponse? = { _ in nil }

        func reportReasons(for kind: String) -> [CommonReportReason] { reportReasonsHandler(kind) }
        func report(target: CommonReportTarget, reason: String, detail: String) async throws {
            try await reportHandler(target, reason, detail)
        }
        func myReports() async throws -> [CommonMyReport] { try await myReportsHandler() }
        func blockedUsers() async throws -> [CommonBlockedUser] { try await blockedUsersHandler() }
        func unblock(memberId: Int64) async throws { try await unblockHandler(memberId) }
        func notices() async throws -> [CommonNotice] { try await noticesHandler() }
        func notice(id: String) async throws -> CommonNotice? { try await noticeHandler(id) }
        func faqs() async throws -> [CommonFaq] { try await faqsHandler() }
        func currentMemberId() async -> Int64? { await currentMemberIdHandler() }
        func createInquiry(type: String, content: String, photoCount: Int) async throws -> InquiryReceipt {
            try await createInquiryHandler(type, content, photoCount)
        }
        func uploadInquiryPhotos(receipt: InquiryReceipt, photosData: [Data]) async throws {
            try await uploadInquiryPhotosHandler(receipt, photosData)
        }
        func myInquiries() async throws -> [InquiryResponse] { try await myInquiriesHandler() }
        func inquiry(id: Int64) async throws -> InquiryResponse? { try await inquiryHandler(id) }
    }

    private final class StubInquiryTransport: InquiryTransportProtocol, @unchecked Sendable {
        var memberId: Int64? = 1
        var createHandler: (String, String) async throws -> InquiryResponse = { _, _ in InquiryResponse(id: 12) }
        var detailHandler: (Int64) async throws -> InquiryResponse = { id in InquiryResponse(id: id, photoCount: 0) }
        var addPhotosHandler: (Int64, [Data]) async throws -> InquiryResponse = { id, photos in
            InquiryResponse(id: id, photoCount: photos.count)
        }
        var mineHandler: () async throws -> [InquiryResponse] = { [] }

        func currentMemberId() async -> Int64? { memberId }
        func createInquiry(category: String, content: String) async throws -> InquiryResponse {
            try await createHandler(category, content)
        }
        func inquiryDetail(id: Int64) async throws -> InquiryResponse {
            try await detailHandler(id)
        }
        func addInquiryPhotos(id: Int64, photos: [Data]) async throws -> InquiryResponse {
            try await addPhotosHandler(id, photos)
        }
        func myInquiries() async throws -> [InquiryResponse] {
            try await mineHandler()
        }
    }

    private final class StubAccountService: AccountServiceProtocol, @unchecked Sendable {
        var fetchMeHandler: (AccountRole?) async throws -> CommonMyProfile = { CommonMyProfile.blank(role: $0) }
        var uploadProfileImageHandler: (Data, AccountRole?) async throws -> CommonMyProfile = { _, role in
            var p = CommonMyProfile.blank(role: role)
            p.photoURL = URL(string: "https://cdn.example.com/profile.jpg")
            return p
        }
        var deleteProfileImageHandler: (AccountRole?) async throws -> CommonMyProfile = { CommonMyProfile.blank(role: $0) }
        var fetchNotificationsHandler: () async throws -> CommonNotificationSettings = { CommonNotificationSettings() }
        var updateNotificationsHandler: (CommonNotificationSettings) async throws -> CommonNotificationSettings = { $0 }
        var changePasswordHandler: (String, String) async throws -> Void = { _, _ in }
        var withdrawHandler: (String) async -> WithdrawResult = { _ in .accepted }
        var logoutHandler: () async throws -> Void = {}

        func fetchMe(roleFallback: AccountRole?) async throws -> CommonMyProfile { try await fetchMeHandler(roleFallback) }
        func uploadProfileImage(_ data: Data, roleFallback: AccountRole?) async throws -> CommonMyProfile {
            try await uploadProfileImageHandler(data, roleFallback)
        }
        func deleteProfileImage(roleFallback: AccountRole?) async throws -> CommonMyProfile {
            try await deleteProfileImageHandler(roleFallback)
        }
        func fetchNotificationSettings() async throws -> CommonNotificationSettings {
            try await fetchNotificationsHandler()
        }
        func updateNotificationSettings(_ settings: CommonNotificationSettings) async throws -> CommonNotificationSettings {
            try await updateNotificationsHandler(settings)
        }
        func changePassword(current: String, new: String) async throws {
            try await changePasswordHandler(current, new)
        }
        func withdraw(password: String) async -> WithdrawResult {
            await withdrawHandler(password)
        }
        func logout() async throws { try await logoutHandler() }
    }

    private final class StubPhotoRecordService: PhotoRecordServiceProtocol, @unchecked Sendable {
        var listHandler: (String) async throws -> [RecordedPhoto] = { _ in [] }
        var uploadHandler: (String, ActivityPhotoPhase, [Data]) async throws -> Void = { _, _, _ in }
        var deleteHandler: (String, Int64) async throws -> Void = { _, _ in }

        func list(applicationId: String) async throws -> [RecordedPhoto] { try await listHandler(applicationId) }
        func upload(applicationId: String, phase: ActivityPhotoPhase, photos: [Data]) async throws {
            try await uploadHandler(applicationId, phase, photos)
        }
        func delete(applicationId: String, photoId: Int64) async throws {
            try await deleteHandler(applicationId, photoId)
        }
    }

    private final class StubBlockBackend: BlockListBackendProtocol, @unchecked Sendable {
        var scope: Int64? = 1
        var requests: [Int] = []
        var pageHandler: (Int) async throws -> Page<BlockedMemberDTO> = { _ in
            Page(content: [BlockedMemberDTO(id: 7, name: "홍길동", blockedAt: "2026-11-16T10:00:00")],
                 page: 0, size: 100, totalElements: 1, totalPages: 1, hasNext: false)
        }
        var blockHandler: (Int64) async throws -> Void = { _ in }
        var unblockHandler: (Int64) async throws -> Void = { _ in }

        func fetchBlocksPage(page: Int, size: Int) async throws -> Page<BlockedMemberDTO> {
            requests.append(page)
            return try await pageHandler(page)
        }
        func block(memberId: Int64) async throws { try await blockHandler(memberId) }
        func unblock(memberId: Int64) async throws { try await unblockHandler(memberId) }
        func currentScopeKey() async -> Int64? { scope }
    }

    private func makeMessage(id: Int64, mine: Bool = false, content: String = "text") -> CommonChatMessage {
        CommonChatMessage(id: String(id), conversationId: "7", senderId: 1, senderName: "상대", mine: mine, content: content, time: "10:00", date: "2026.11.16")
    }

    private func makeConversation(
        id: String = "7",
        watermark: Int64 = 0,
        myLastReadMessageId: Int64 = 0,
        blocked: Bool = false
    ) -> CommonConversation {
        CommonConversation(
            id: id,
            title: "상대방",
            counterpartRole: .creator,
            counterpartId: "77",
            blocked: blocked,
            myLastReadMessageId: myLastReadMessageId,
            counterpartLastReadMessageId: watermark
        )
    }

    // MARK: - 1. Formatters, Role Labels & Theme Mode

    func testCommonFormattersAndRoleLabelsAndThemeMode() {
        XCTAssertEqual(
            CommonFormatters.resolveImageURL("/uploads/space.jpg", baseURL: URL(string: "https://example.com/")!)?.absoluteString,
            "https://example.com/uploads/space.jpg"
        )
        XCTAssertEqual(
            CommonFormatters.resolveImageURL("https://cdn.example.com/a.png")?.absoluteString,
            "https://cdn.example.com/a.png"
        )
        XCTAssertNil(CommonFormatters.resolveImageURL("file:///etc/passwd"))
        XCTAssertNil(CommonFormatters.resolveImageURL("content://media/1"))
        XCTAssertNil(CommonFormatters.resolveImageURL("  "))

        let seoulLocal = CommonFormatters.parseDateTime("2026-11-18T10:31:00")
        XCTAssertNotNil(seoulLocal)
        XCTAssertEqual(CommonFormatters.ymd(seoulLocal!), "2026.11.18")

        let utcLate = CommonFormatters.parseDateTime("2026-11-18T20:00:00.123Z")
        XCTAssertNotNil(utcLate)
        XCTAssertEqual(CommonFormatters.ymd(utcLate!), "2026.11.19")

        XCTAssertNotNil(CommonFormatters.parseDate("2026-11-18"))
        XCTAssertNil(CommonFormatters.parseDate("2026-02-30"))

        let now = CommonFormatters.parseDateTime("2026-11-18T12:00:00+09:00")!
        XCTAssertEqual(CommonFormatters.agoLabel("2026-11-18T11:59:30+09:00", now: now), "방금")
        XCTAssertEqual(CommonFormatters.agoLabel("2026-11-18T11:55:00+09:00", now: now), "5분 전")
        XCTAssertEqual(CommonFormatters.agoLabel("2026-11-18T09:00:00+09:00", now: now), "3시간 전")
        XCTAssertEqual(CommonFormatters.agoLabel("2026-11-16T12:00:00+09:00", now: now), "2일 전")
        XCTAssertEqual(CommonFormatters.agoLabel("2026-11-01T12:00:00+09:00", now: now), "2026.11.01")

        XCTAssertEqual(CommonFormatters.shortDate("2026.10.16"), "10.16")
        XCTAssertEqual(CommonFormatters.md(seoulLocal!), "11.18")
        XCTAssertEqual(CommonFormatters.clockTime("2026-11-16T10:35:00+09:00"), "10:35")
        XCTAssertEqual(CommonFormatters.dayLabel("2026-11-16T10:35:00+09:00"), "2026.11.16")
        XCTAssertEqual(CommonFormatters.shortChatTime("2026-11-16T10:35:00", todayYMD: "2026-11-16"), "10:35")
        XCTAssertEqual(CommonFormatters.shortChatTime("2026-10-10T10:35:00", todayYMD: "2026-11-16"), "10.10")
        XCTAssertEqual(CommonFormatters.formatWon(85000), "85,000원")
        XCTAssertEqual(CommonFormatters.maskPhone("01012345678"), "010-****-5678")
        XCTAssertEqual(CommonFormatters.maskPhone("010123"), "")
        XCTAssertEqual(CommonFormatters.formatBytes(512), "512B")
        XCTAssertEqual(CommonFormatters.formatBytes(Int64(24.3 * 1024 * 1024)), "24.3MB")

        XCTAssertEqual(CommonRoleLabels.unreadLabel(99), "99")
        XCTAssertEqual(CommonRoleLabels.unreadLabel(100), "99+")
        XCTAssertEqual(CommonRoleLabels.mobileRole(from: "USER"), .creator)
        XCTAssertEqual(CommonRoleLabels.mobileRole(from: "PROVIDER"), .provider)
        XCTAssertNil(CommonRoleLabels.mobileRole(from: "ADMIN"))

        let providerTiles = CommonRoleLabels.quickTiles(role: .provider, hasFavorites: true, hasReviews: true)
        XCTAssertEqual(providerTiles.map(\.label), ["받은 신청", "채팅"])
        let creatorMinimal = CommonRoleLabels.quickTiles(role: .creator, hasFavorites: false, hasReviews: false)
        XCTAssertEqual(creatorMinimal.map(\.label), ["신청 내역", "채팅"])
        let creatorAll = CommonRoleLabels.quickTiles(role: .creator, hasFavorites: true, hasReviews: true)
        XCTAssertEqual(creatorAll.map(\.label), ["신청 내역", "찜한 공간", "내 후기", "채팅"])
        XCTAssertTrue(CommonRoleLabels.quickTiles(role: nil, hasFavorites: true, hasReviews: true).isEmpty)

        XCTAssertEqual(CommonRoleLabels.emptyChatText(for: .creator).action, "공간 둘러보기")
        XCTAssertEqual(CommonRoleLabels.emptyChatText(for: .provider).action, "내 공간 보기")
        XCTAssertNil(CommonRoleLabels.emptyChatText(for: nil).action)

        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let themeStore = ThemeModeStore(defaults: defaults)
        XCTAssertEqual(themeStore.mode, .system)
        XCTAssertNil(themeStore.mode.colorScheme)
        themeStore.mode = .dark
        XCTAssertEqual(ThemeModeStore(defaults: defaults).mode, .dark)
        XCTAssertEqual(ThemeMode.light.colorScheme, .light)
        XCTAssertEqual(ThemeMode.dark.colorScheme, .dark)
    }

    // MARK: - 2. Chat Read Position (Forward-Only + Stop on Hidden + Retry on Failure)

    func testChatReadWatermarkAdvancesForwardStopsWhenHiddenAndNeverRegresses() async {
        let gate = AsyncGate()
        var marked: [Int64] = []
        let chat = StubChatService()
        chat.conversationHandler = { _ in self.makeConversation() }
        chat.messagesHandler = { _, after, _, _ in
            await gate.awaitGate()
            return after == nil ? [self.makeMessage(id: 1), self.makeMessage(id: 2)] : [self.makeMessage(id: 3)]
        }
        chat.markReadHandler = { _, lastId in
            marked.append(lastId)
        }

        let vm = ChatRoomViewModel(conversationId: "7", role: .provider, service: chat)
        await gate.waitUntilEntered()
        await vm.visibleMessagesChanged(lastId: nil)
        await gate.open()
        await vm.waitForInitialLoad()

        XCTAssertTrue(marked.isEmpty)

        await vm.visibleMessagesChanged(lastId: 1)
        XCTAssertEqual(marked, [1])
        XCTAssertEqual(vm.acknowledgedMessageId, 1)

        // Room hidden -> nil stops marking even when poll receives message 3.
        await vm.visibleMessagesChanged(lastId: nil)
        await vm.pollNewMessages()
        XCTAssertEqual(marked, [1])

        // Smaller ID never regresses or fires markRead.
        await vm.visibleMessagesChanged(lastId: 1)
        XCTAssertEqual(marked, [1])

        // Moving forward to 3 marks 3.
        await vm.visibleMessagesChanged(lastId: 3)
        XCTAssertEqual(marked, [1, 3])
        XCTAssertEqual(vm.acknowledgedMessageId, 3)

        // Regressing to 2 after acknowledging 3 does not mark 2.
        await vm.visibleMessagesChanged(lastId: 2)
        XCTAssertEqual(marked, [1, 3])
        XCTAssertEqual(vm.acknowledgedMessageId, 3)
    }

    func testFailedMarkReadKeepsWatermarkPendingAndRetriesOnPoll() async {
        var marked: [Int64] = []
        var metadataReads = 0
        let chat = StubChatService()
        chat.conversationHandler = { _ in
            metadataReads += 1
            if metadataReads == 2 { throw StubError.network }
            return self.makeConversation(watermark: 3)
        }
        chat.messagesHandler = { _, after, _, _ in
            after == nil
                ? [self.makeMessage(id: 2, mine: false), self.makeMessage(id: 3, mine: true)]
                : []
        }
        chat.markReadHandler = { _, lastId in
            marked.append(lastId)
            if marked.count == 1 {
                throw StubError.network
            }
        }

        let vm = ChatRoomViewModel(conversationId: "7", role: .provider, service: chat)
        await vm.waitForInitialLoad()

        await vm.visibleMessagesChanged(lastId: 3)
        XCTAssertTrue(marked.isEmpty)
        XCTAssertEqual(vm.acknowledgedMessageId, 0)

        await vm.visibleMessagesChanged(lastId: 2)
        XCTAssertEqual(marked, [2])
        XCTAssertEqual(vm.acknowledgedMessageId, 0)

        await vm.pollNewMessages()
        await vm.pollNewMessages()
        XCTAssertEqual(marked, [2, 2])
        XCTAssertEqual(vm.acknowledgedMessageId, 2)
        let loaded = vm.messages.dataOrNil ?? []
        XCTAssertEqual(loaded.count, 2)
        XCTAssertTrue(loaded.last!.readBy(counterpartLastReadMessageId: vm.conversation?.counterpartLastReadMessageId ?? 0))
    }

    func testReadReceiptsAndMetadataOverlapWithLocalBlock() async {
        XCTAssertFalse(makeMessage(id: 1, mine: true).readBy(counterpartLastReadMessageId: 0))
        XCTAssertTrue(makeMessage(id: 2, mine: true).readBy(counterpartLastReadMessageId: 2))
        XCTAssertFalse(makeMessage(id: 3, mine: true).readBy(counterpartLastReadMessageId: 2))
        XCTAssertFalse(makeMessage(id: 1, mine: false).readBy(counterpartLastReadMessageId: 2))
        XCTAssertFalse(CommonChatMessage(id: "invalid", mine: true).readBy(counterpartLastReadMessageId: 2))

        let gate = AsyncGate()
        var delayMetadata = false
        let chat = StubChatService()
        chat.conversationHandler = { _ in
            if delayMetadata {
                await gate.awaitGate()
            }
            return self.makeConversation(blocked: false)
        }

        let vm = ChatRoomViewModel(conversationId: "7", role: .provider, service: chat)
        await vm.waitForInitialLoad()

        delayMetadata = true
        let pollTask = Task { await vm.pollNewMessages() }
        await gate.waitUntilEntered()
        await vm.block {}
        XCTAssertEqual(vm.conversation?.blocked, true)

        await gate.open()
        await pollTask.value
        XCTAssertEqual(vm.conversation?.blocked, true)
    }

    // MARK: - 3. Chat Older Pagination & 5s Polling & Send & Filter

    func testOlderPagesPrependStopAtShortPageAndSuppressAutoRetryAfterFailure() async {
        let all = Array(1...120).map { Int64($0) }
        var olderCalls = 0
        var shouldFailOlder = false

        let chat = StubChatService()
        chat.conversationHandler = { _ in self.makeConversation() }
        chat.messagesHandler = { _, after, before, size in
            if let before {
                olderCalls += 1
                if shouldFailOlder { throw StubError.network }
                let limit = size ?? 50
                return all.filter { $0 < before }.suffix(limit).map { self.makeMessage(id: $0) }
            }
            if let after {
                return all.filter { $0 > after }.map { self.makeMessage(id: $0) }
            }
            return all.suffix(size ?? 50).map { self.makeMessage(id: $0) }
        }

        let vm = ChatRoomViewModel(conversationId: "7", role: .provider, service: chat)
        await vm.waitForInitialLoad()

        XCTAssertEqual(vm.messages.dataOrNil?.compactMap { Int64($0.id) }, Array(71...120).map { Int64($0) })
        XCTAssertTrue(vm.hasOlder)

        shouldFailOlder = true
        await vm.loadOlder(auto: true)
        XCTAssertTrue(vm.olderFailed)
        XCTAssertNotNil(vm.error)
        XCTAssertEqual(olderCalls, 1)

        // Auto retries are suppressed while olderFailed == true.
        await vm.loadOlder(auto: true)
        await vm.loadOlder(auto: true)
        XCTAssertEqual(olderCalls, 1)

        // Manual retry clears failure and prepends page.
        shouldFailOlder = false
        await vm.loadOlder(auto: false)
        XCTAssertEqual(olderCalls, 2)
        XCTAssertFalse(vm.olderFailed)
        XCTAssertEqual(vm.messages.dataOrNil?.compactMap { Int64($0.id) }, Array(21...120).map { Int64($0) })
        XCTAssertTrue(vm.hasOlder)

        // Short page (20 < 50) stops pagination.
        await vm.loadOlder(auto: false)
        XCTAssertEqual(olderCalls, 3)
        XCTAssertFalse(vm.hasOlder)
        XCTAssertEqual(vm.messages.dataOrNil?.compactMap { Int64($0.id) }, all)

        // Extra loadOlder makes no network request.
        await vm.loadOlder(auto: false)
        XCTAssertEqual(olderCalls, 3)
    }

    func testOlderPagingStopsOnDuplicatePageAndPollingAppendsOnlyUnseenMessages() async {
        var all: [Int64] = []
        var olderCalls = 0
        let chat = StubChatService()
        chat.conversationHandler = { _ in self.makeConversation() }
        chat.messagesHandler = { _, after, before, _ in
            if before != nil {
                olderCalls += 1
                return Array(51...100).map { self.makeMessage(id: Int64($0)) }
            }
            if let after {
                return all.filter { $0 > after }.map { self.makeMessage(id: $0) }
            }
            return all.map { self.makeMessage(id: $0) }
        }

        // Empty room receives first polled message.
        let emptyVm = ChatRoomViewModel(conversationId: "7", role: .provider, service: chat)
        await emptyVm.waitForInitialLoad()
        XCTAssertEqual(emptyVm.messages.dataOrNil, [])
        all.append(1)
        await emptyVm.pollNewMessages()
        XCTAssertEqual(emptyVm.messages.dataOrNil?.map(\.id), ["1"])

        // Polling unseen vs already seen messages does not duplicate.
        all.append(2)
        await emptyVm.pollNewMessages()
        await emptyVm.pollNewMessages()
        XCTAssertEqual(emptyVm.messages.dataOrNil?.map(\.id), ["1", "2"])

        // Duplicate older response stops pagination.
        all = Array(51...100).map { Int64($0) }
        let dupVm = ChatRoomViewModel(conversationId: "7", role: .provider, service: chat)
        await dupVm.waitForInitialLoad()
        XCTAssertTrue(dupVm.hasOlder)
        await dupVm.loadOlder()
        XCTAssertFalse(dupVm.hasOlder)
        await dupVm.loadOlder()
        XCTAssertEqual(olderCalls, 1)
    }

    @Observable
    fileprivate final class ChatScrollFixture {
        var messages = Array(1...35)
        var sentID: Int?
    }

    private struct ChatScrollFixtureView: View {
        let fixture: ChatScrollFixture

        var body: some View {
            ChatMessageScrollView(latestID: fixture.messages.last, sentID: fixture.sentID) {
                LazyVStack {
                    ForEach(fixture.messages, id: \.self) { id in
                        Text("Message \(id)").frame(height: 60).id(id)
                    }
                }
            }
        }
    }

    func testChatScrollPreservesHistoryOnIncomingMessageAndFollowsOwnSend() async throws {
        let fixture = ChatScrollFixture()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let hosting = UIHostingController(rootView: ChatScrollFixtureView(fixture: fixture))
        window.rootViewController = hosting
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        func findScrollView(in view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScrollView(in: $0) }.first
        }
        func waitForLayout() async throws {
            try await Task.sleep(for: .milliseconds(350))
        }
        func isAtBottom(_ scrollView: UIScrollView) -> Bool {
            let remaining = scrollView.contentSize.height + scrollView.adjustedContentInset.bottom
                - scrollView.bounds.maxY
            return remaining <= 5
        }
        @MainActor
        func waitUntil(timeoutMs: Int = 2000, condition: () -> Bool) async throws {
            let stepMs = 50
            let attempts = max(1, timeoutMs / stepMs)
            for _ in 0..<attempts {
                hosting.view.layoutIfNeeded()
                if condition() { return }
                try await Task.sleep(for: .milliseconds(stepMs))
            }
        }

        try await waitForLayout()
        let scrollView = try XCTUnwrap(findScrollView(in: hosting.view))
        try await waitUntil { isAtBottom(scrollView) }
        XCTAssertTrue(isAtBottom(scrollView))
        scrollView.setContentOffset(CGPoint(x: 0, y: 120), animated: false)
        try await waitForLayout()
        let historyOffset = scrollView.contentOffset.y

        fixture.messages.append(36)
        try await waitUntil { abs(scrollView.contentOffset.y - historyOffset) <= 3 }
        XCTAssertEqual(scrollView.contentOffset.y, historyOffset, accuracy: 3)

        fixture.messages.append(37)
        fixture.sentID = 37
        try await waitUntil { isAtBottom(scrollView) }
        XCTAssertTrue(isAtBottom(scrollView))

        fixture.messages.append(38)
        try await waitUntil { isAtBottom(scrollView) }
        XCTAssertTrue(isAtBottom(scrollView))
    }

    func testPollingAfterSendFetchesMissingIncomingMessageAndKeepsOrder() async {
        var cursors: [Int64?] = []
        let chat = StubChatService()
        chat.conversationHandler = { _ in self.makeConversation() }
        chat.messagesHandler = { _, after, _, _ in
            cursors.append(after)
            switch after {
            case nil: return [self.makeMessage(id: 11, mine: false)]
            case 11: return [self.makeMessage(id: 12, mine: false), self.makeMessage(id: 13, mine: true)]
            default: return []
            }
        }
        chat.sendMessageHandler = { _, _ in self.makeMessage(id: 13, mine: true) }

        let vm = ChatRoomViewModel(conversationId: "7", service: chat)
        await vm.waitForInitialLoad()
        vm.onInput("답장")
        await vm.send()
        await vm.pollNewMessages()
        await vm.pollNewMessages()

        XCTAssertEqual(cursors, [nil, 11, 13])
        XCTAssertEqual(vm.messages.dataOrNil?.map(\.id), ["11", "12", "13"])
        XCTAssertEqual(vm.lastSentMessageID, "13")
    }

    func testOwnReplyDoesNotMarkUnfetchedIncomingMessagesRead() async {
        var marked: [Int64] = []
        let chat = StubChatService()
        chat.conversationHandler = { _ in self.makeConversation() }
        chat.messagesHandler = { _, after, _, _ in
            switch after {
            case nil: return [self.makeMessage(id: 11, mine: false)]
            case 11: return [self.makeMessage(id: 12, mine: false), self.makeMessage(id: 13, mine: true)]
            default: return []
            }
        }
        chat.sendMessageHandler = { _, _ in self.makeMessage(id: 13, mine: true) }
        chat.markReadHandler = { _, lastId in
            marked.append(lastId)
        }

        let vm = ChatRoomViewModel(conversationId: "7", service: chat)
        await vm.waitForInitialLoad()

        vm.onInput("답장")
        await vm.send()
        await vm.visibleMessagesChanged(lastId: 13)

        XCTAssertTrue(marked.isEmpty)
        XCTAssertEqual(vm.acknowledgedMessageId, 0)

        await vm.pollNewMessages()
        await vm.visibleMessagesChanged(lastId: 12)

        XCTAssertEqual(marked, [12])
        XCTAssertEqual(vm.acknowledgedMessageId, 12)
    }

    func testAlreadyReadConversationSkipsMarkReadEvenWhenMessagesArriveBeforeConversation() async {
        let dto = ConversationDTO(
            id: 7,
            spaceId: 42,
            spaceTitle: "배곧 공간",
            counterpart: CounterpartDTO(id: 77, name: "상대방", role: "USER"),
            myLastReadMessageId: 50,
            counterpartLastReadMessageId: 48,
            blockedByMe: false
        )
        let mapped = LiveChatService.mapConversation(dto, todayYMD: "2026-11-16")
        XCTAssertEqual(mapped.myLastReadMessageId, 50)
        XCTAssertEqual(mapped.counterpartLastReadMessageId, 48)

        let conversationGate = AsyncGate()
        var marked: [Int64] = []
        let chat = StubChatService()
        chat.conversationHandler = { _ in
            await conversationGate.awaitGate()
            return self.makeConversation(myLastReadMessageId: 50)
        }
        chat.messagesHandler = { _, after, _, _ in
            switch after {
            case nil:
                return [self.makeMessage(id: 49, mine: false), self.makeMessage(id: 50, mine: false)]
            case 50:
                return [self.makeMessage(id: 51, mine: false)]
            default:
                return []
            }
        }
        chat.markReadHandler = { _, lastId in
            marked.append(lastId)
        }

        let vm = ChatRoomViewModel(conversationId: "7", role: .provider, service: chat)
        await vm.waitForMessagesLoad()
        await conversationGate.waitUntilEntered()

        // Messages became visible before conversation metadata resolved; must NOT mark read prematurely.
        await vm.visibleMessagesChanged(lastId: 50)
        XCTAssertTrue(marked.isEmpty)

        // Conversation resolves with myLastReadMessageId == 50; still 0 markRead calls.
        await conversationGate.open()
        await vm.waitForInitialLoad()
        XCTAssertEqual(vm.acknowledgedMessageId, 50)
        XCTAssertTrue(marked.isEmpty)

        // Repeating visibility for already-read ID 50 still sends 0 markRead calls.
        await vm.visibleMessagesChanged(lastId: 50)
        XCTAssertTrue(marked.isEmpty)

        // New unread incoming message 51 triggers markRead once.
        await vm.pollNewMessages()
        await vm.visibleMessagesChanged(lastId: 51)
        XCTAssertEqual(marked, [51])
        XCTAssertEqual(vm.acknowledgedMessageId, 51)
    }

    func testSendMessageSuccessAndBlockedMemberFailureAndChatListFilter() async {
        var failMode = 0
        let chat = StubChatService()
        chat.conversationHandler = { _ in self.makeConversation() }
        chat.messagesHandler = { _, _, _, _ in [] }
        chat.sendMessageHandler = { _, content in
            if failMode == 1 {
                throw APIError(kind: .server, status: 403, body: APIErrorBody(code: "BLOCKED_MEMBER", message: "메시지를 보낼 수 없는 상대예요."))
            }
            if failMode == 2 {
                throw StubError.network
            }
            return self.makeMessage(id: 10, mine: true, content: content)
        }

        let vm = ChatRoomViewModel(conversationId: "7", role: .provider, service: chat)
        await vm.waitForInitialLoad()

        vm.onInput("안녕하세요")
        await vm.send()
        XCTAssertEqual(vm.input, "")
        XCTAssertEqual(vm.messages.dataOrNil?.map(\.content), ["안녕하세요"])

        failMode = 1
        vm.onInput("차단 테스트")
        await vm.send()
        XCTAssertEqual(vm.input, "차단 테스트")
        XCTAssertEqual(vm.error, "메시지를 보낼 수 없는 상대예요.")

        failMode = 2
        await vm.send()
        XCTAssertEqual(vm.error, "메시지를 보내지 못했어요. 잠시 뒤 다시 시도해 주세요.")

        // ChatList filter, search, and quiet refresh generation guard.
        let list = [
            CommonConversation(id: "1", title: "박제공", lastMessage: "네 가능해요", counterpartRole: .provider, context: "배곧 팝업"),
            CommonConversation(id: "2", title: "김창작", lastMessage: "문의드려요", counterpartRole: .creator, context: "정왕 공방"),
        ]
        XCTAssertEqual(list.filtered(by: .provider).map(\.id), ["1"])
        XCTAssertEqual(list.filtered(by: .creator).map(\.id), ["2"])
        XCTAssertEqual(list.matching("배곧").map(\.id), ["1"])
        XCTAssertEqual(list.matching("문의").map(\.id), ["2"])

        let gate1 = AsyncGate()
        let gate2 = AsyncGate()
        var call = 0
        let listChat = StubChatService()
        listChat.conversationsHandler = {
            call += 1
            if call == 1 { return list }
            if call == 2 {
                await gate1.awaitGate()
                return [CommonConversation(id: "old", title: "old")]
            }
            await gate2.awaitGate()
            return [CommonConversation(id: "new", title: "new")]
        }
        let listVm = ChatListViewModel(role: .creator, service: listChat)
        await listVm.waitForLoad()
        XCTAssertEqual(listVm.state.dataOrNil?.count, 2)

        let staleQuiet = Task { await listVm.refreshQuietly() }
        await gate1.waitUntilEntered()
        listVm.reload()
        await gate2.waitUntilEntered()
        await gate1.open()
        await staleQuiet.value
        // Stale quiet result must not overwrite active reload.
        XCTAssertNil(listVm.state.dataOrNil)

        await gate2.open()
        await listVm.waitForLoad()
        XCTAssertEqual(listVm.state.dataOrNil?.map(\.id), ["new"])
    }

    // MARK: - 4. 1:1 Inquiry Two-Step Submission & Reconciliation

    func testInquiryPhotoFailureRetriesExistingReceiptWithoutRecreatingInquiry() async {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let storageDir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: storageDir)
        }

        var creates = 0
        var uploads = 0
        var uploadedIds: [Int64] = []

        let support = StubSupportService()
        support.createInquiryHandler = { type, content, photoCount in
            creates += 1
            XCTAssertEqual(type, "계정")
            XCTAssertEqual(content, "내용")
            XCTAssertEqual(photoCount, 1)
            return InquiryReceipt(id: 12, ownerId: 1)
        }
        support.uploadInquiryPhotosHandler = { receipt, photosData in
            uploads += 1
            uploadedIds.append(receipt.id)
            XCTAssertEqual(photosData, [Data([1, 2, 3])])
            if uploads == 1 {
                throw StubError.network
            }
        }

        let first = InquiryViewModel(
            service: support,
            ownerId: 1,
            defaults: defaults,
            storageBaseDirectory: storageDir
        )
        var sentCount = 0
        var failedMessage: String?

        await first.send(
            type: "계정",
            content: " 내용 ",
            photosData: [Data([1, 2, 3])],
            onSent: { sentCount += 1 },
            onFailed: { failedMessage = $0 }
        )

        XCTAssertEqual(sentCount, 0)
        XCTAssertTrue(failedMessage?.contains("문의는 접수") == true)
        XCTAssertEqual(first.pending?.receipt.id, 12)
        XCTAssertEqual(creates, 1)
        let store = PendingInquiryStore(baseDirectory: storageDir, defaults: defaults)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL(for: 1).path))
        XCTAssertNil(defaults.object(forKey: AccountStateCleaner.StorageScope.legacyInquiryKey(for: 1)))

        // Restored VM for same owner picks up pending receipt and retries upload without recreating inquiry.
        let restored = InquiryViewModel(
            service: support,
            ownerId: 1,
            defaults: defaults,
            storageBaseDirectory: storageDir
        )
        XCTAssertEqual(restored.pending?.receipt.id, 12)

        await restored.send(
            type: "계정",
            content: "내용",
            photosData: [],
            onSent: { sentCount += 1 },
            onFailed: { XCTFail($0) }
        )

        XCTAssertEqual(creates, 1)
        XCTAssertEqual(uploads, 2)
        XCTAssertEqual(uploadedIds, [12, 12])
        XCTAssertEqual(sentCount, 1)
        XCTAssertNil(restored.pending)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.directoryURL(for: 1).path))
        XCTAssertNil(
            InquiryViewModel(
                service: support,
                ownerId: 1,
                defaults: defaults,
                storageBaseDirectory: storageDir
            ).pending
        )
    }

    func testInquirySyncOwnerReadsMemberIdFromInjectedService() async {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let storageDir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: storageDir)
        }

        let support = StubSupportService()
        support.createInquiryHandler = { _, _, _ in InquiryReceipt(id: 30, ownerId: 42) }
        support.uploadInquiryPhotosHandler = { _, _ in throw StubError.network }
        let owner = InquiryViewModel(
            service: support,
            ownerId: 42,
            defaults: defaults,
            storageBaseDirectory: storageDir
        )
        await owner.send(type: "계정", content: "내용", photosData: [Data([1])], onSent: {}, onFailed: { _ in })
        XCTAssertEqual(owner.pending?.receipt.id, 30)

        support.currentMemberIdHandler = { 42 }
        let restored = InquiryViewModel(
            service: support,
            defaults: defaults,
            storageBaseDirectory: storageDir
        )
        XCTAssertNil(restored.pending)
        await restored.syncOwnerFromSession()
        XCTAssertEqual(restored.pending?.receipt.id, 30)
    }

    func testInquiryMigratesLegacyUserDefaultsToFileAndCleansCorruptLegacyEntry() throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let storageDir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: storageDir)
        }

        let legacyUpload = PendingInquiryUpload(
            receipt: InquiryReceipt(id: 77, ownerId: 9),
            type: "계정",
            content: "레거시 문의",
            photosData: [Data([0x89, 0x50, 0x4E, 0x47])]
        )
        let legacyKey = AccountStateCleaner.StorageScope.legacyInquiryKey(for: 9)
        defaults.set(try JSONEncoder().encode(legacyUpload), forKey: legacyKey)

        let support = StubSupportService()
        let vm = InquiryViewModel(
            service: support,
            ownerId: 9,
            defaults: defaults,
            storageBaseDirectory: storageDir
        )
        XCTAssertEqual(vm.pending, legacyUpload)
        XCTAssertNil(defaults.object(forKey: legacyKey))
        let store = PendingInquiryStore(baseDirectory: storageDir, defaults: defaults)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL(for: 9).path))

        // Corrupt legacy key for another owner is removed safely without crashing.
        let corruptKey = AccountStateCleaner.StorageScope.legacyInquiryKey(for: 10)
        defaults.set(Data("corrupt".utf8), forKey: corruptKey)
        let corruptVm = InquiryViewModel(
            service: support,
            ownerId: 10,
            defaults: defaults,
            storageBaseDirectory: storageDir
        )
        XCTAssertNil(corruptVm.pending)
        XCTAssertNil(defaults.object(forKey: corruptKey))
    }

    func testInquiryUploadReconciliationAvoidsDuplicateUploadAndDetectsPartialMismatch() async throws {
        let transport = StubInquiryTransport()
        var addCalls = 0
        transport.addPhotosHandler = { id, photos in
            addCalls += 1
            return InquiryResponse(id: id, photoCount: photos.count)
        }
        let service = LiveSupportService(inquiryTransport: transport)
        let receipt = InquiryReceipt(id: 55, ownerId: 1)

        // Server already has matching photoCount -> skip upload.
        transport.detailHandler = { _ in InquiryResponse(id: 55, photoCount: 2) }
        try await service.uploadInquiryPhotos(receipt: receipt, photosData: [Data([1]), Data([2])])
        XCTAssertEqual(addCalls, 0)

        // Server has 0 photos -> upload proceeds.
        transport.detailHandler = { _ in InquiryResponse(id: 55, photoCount: 0) }
        try await service.uploadInquiryPhotos(receipt: receipt, photosData: [Data([1]), Data([2])])
        XCTAssertEqual(addCalls, 1)

        // Partial mismatch -> throws without uploading again.
        transport.detailHandler = { _ in InquiryResponse(id: 55, photoCount: 1) }
        do {
            try await service.uploadInquiryPhotos(receipt: receipt, photosData: [Data([1]), Data([2])])
            XCTFail("Expected partialPhotoMismatch")
        } catch let error as SupportServiceError {
            XCTAssertEqual(error, .partialPhotoMismatch)
        }
        XCTAssertEqual(addCalls, 1)
    }

    func testInquiryFinishAcceptedAndOwnerChangeDiscardsStaleReceipt() async {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        let storageDir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: storageDir)
        }

        let support = StubSupportService()
        support.createInquiryHandler = { _, _, _ in InquiryReceipt(id: 21, ownerId: 7) }
        support.uploadInquiryPhotosHandler = { _, _ in throw StubError.network }

        let vm = InquiryViewModel(
            service: support,
            ownerId: 7,
            defaults: defaults,
            storageBaseDirectory: storageDir
        )
        await vm.send(type: "계정", content: "문의", photosData: [Data([9])], onSent: {}, onFailed: { _ in })
        XCTAssertEqual(vm.pending?.receipt.id, 21)

        // Switching to another account drops stale receipt.
        vm.updateOwnerId(8)
        XCTAssertNil(vm.pending)
        var finished = false
        vm.finishAcceptedInquiry { finished = true }
        XCTAssertFalse(finished)

        // Explicit finish on owner 7 clears pending receipt.
        let vmOwner7 = InquiryViewModel(
            service: support,
            ownerId: 7,
            defaults: defaults,
            storageBaseDirectory: storageDir
        )
        vmOwner7.updateOwnerId(7)
        await vmOwner7.send(type: "계정", content: "문의", photosData: [Data([9])], onSent: {}, onFailed: { _ in })
        XCTAssertNotNil(vmOwner7.pending)
        vmOwner7.finishAcceptedInquiry { finished = true }
        XCTAssertTrue(finished)
        XCTAssertNil(vmOwner7.pending)
    }

    func testInquiryHistoryListAndDetailMapping() async {
        let support = StubSupportService()
        support.myInquiriesHandler = {
            [
                InquiryResponse(id: 9, category: "PAYMENT", content: "환불 문의", status: "WAITING", createdAt: "2026-11-18T10:00:00"),
                InquiryResponse(id: 0, category: "ACCOUNT", content: "무시"),
                InquiryResponse(id: 9, category: "PAYMENT", content: "중복"),
                InquiryResponse(id: 4, category: "UNKNOWN", content: "기타", status: "UNKNOWN"),
            ]
        }
        support.inquiryHandler = { id in
            InquiryResponse(
                id: id,
                category: "ACCOUNT",
                content: "비밀번호 문의",
                status: "ANSWERED",
                answer: "처리 완료되었습니다.",
                answeredAt: "2026-11-19T09:00:00",
                photoCount: 2,
                createdAt: "2026-11-18T10:00:00"
            )
        }

        let listVm = InquiryHistoryViewModel(detailId: nil, service: support)
        await listVm.waitForLoad()
        let entries = listVm.listState.dataOrNil ?? []
        XCTAssertEqual(entries.map(\.id), [9, 4])
        XCTAssertEqual(entries[0].category, "결제·환불")
        XCTAssertEqual(entries[0].status, "답변 대기")
        XCTAssertNil(entries[1].status)

        let detailVm = InquiryHistoryViewModel(detailId: 9, service: support)
        await detailVm.waitForLoad()
        let detail = detailVm.detailState.dataOrNil ?? nil
        XCTAssertEqual(detail?.status, "답변 완료")
        XCTAssertEqual(detail?.answer, "처리 완료되었습니다.")
        XCTAssertEqual(detail?.answeredDate, "2026.11.19")
        XCTAssertEqual(detail?.photoCount, 2)
    }

    // MARK: - 5. Report Validation & Notice Category Guard

    func testReportValidationKindsMaxLengthAndDuplicateSubmitGuard() async {
        for kind in [CommonReportKinds.space, CommonReportKinds.post, CommonReportKinds.comment, CommonReportKinds.user] {
            XCTAssertEqual(CommonReportCatalog.reportReasons(for: kind).count, 6)
        }
        XCTAssertTrue(CommonReportCatalog.reportReasons(for: CommonReportKinds.chat).isEmpty)

        let support = StubSupportService()
        let chatVm = ReportViewModel(
            target: CommonReportTarget(kind: CommonReportKinds.chat, id: "1", title: "채팅"),
            service: support
        )
        chatVm.onDetail("신고 내용")
        XCTAssertFalse(chatVm.canSubmit)
        await chatVm.submit()
        XCTAssertEqual(chatVm.phase, .failed)

        let gate = AsyncGate()
        var sentReasons: [String] = []
        support.reportHandler = { _, reason, _ in
            sentReasons.append(reason)
            await gate.awaitGate()
        }

        let vm = ReportViewModel(
            target: CommonReportTarget(kind: CommonReportKinds.space, id: "1024", title: "공간"),
            service: support
        )
        vm.onDetail("   \n  ")
        XCTAssertFalse(vm.canSubmit)

        vm.onDetail(String(repeating: "가", count: 1200))
        XCTAssertEqual(vm.detail.count, ReportViewModel.detailMaxLength)
        XCTAssertTrue(vm.canSubmit)

        vm.selectReason(1)
        let firstSubmit = Task { await vm.submit() }
        await gate.waitUntilEntered()
        XCTAssertEqual(vm.phase, .sending)

        // Duplicate tap while sending is ignored.
        await vm.submit()
        XCTAssertEqual(sentReasons.count, 1)

        await gate.open()
        await firstSubmit.value
        XCTAssertEqual(vm.phase, .done)
        XCTAssertEqual(sentReasons, ["FALSE_INFORMATION"])

        vm.backToEditing()
        XCTAssertEqual(vm.phase, .editing)
        XCTAssertEqual(vm.detail.count, 1000)

        XCTAssertEqual(CommonReportStatus.unknown.label, "")
        XCTAssertEqual(CommonReportStatus.reviewing.label, "검토 중")
        XCTAssertEqual(CommonReportStatus.done.label, "처리 완료")
        XCTAssertEqual(CommonReportStatus.dismissed.label, "기각")
    }

    func testNoticeDetailIgnoresMismatchedId() async {
        let support = StubSupportService()
        support.noticeHandler = { _ in
            CommonNotice(id: "99", tag: "공지", title: "다른 공지", date: "2026.11.01", body: ["본문"])
        }
        let vm = NoticeDetailViewModel(noticeId: "2", service: support)
        await vm.waitForLoad()
        XCTAssertNil(vm.state.dataOrNil ?? nil)
    }

    // MARK: - 6. Account Withdraw, Profile Photo Tone, Notification Freshness, BlockList & PhotoRecord

    func testWithdrawResultMappingAndAccountInfoViewModel() async {
        XCTAssertEqual(
            LiveAccountService.mapWithdrawError(APIError(kind: .server, status: 404, body: APIErrorBody(code: "MEMBER_NOT_FOUND"))),
            .accepted
        )
        XCTAssertEqual(
            LiveAccountService.mapWithdrawError(APIError(kind: .server, status: 400, body: APIErrorBody(code: "PASSWORD_MISMATCH"))),
            .wrongPassword
        )
        XCTAssertEqual(
            LiveAccountService.mapWithdrawError(APIError(kind: .server, status: 409, body: APIErrorBody(code: "WITHDRAWAL_BLOCKED_BY_APPLICATION"))),
            .blockedByReservation
        )
        XCTAssertEqual(LiveAccountService.mapWithdrawError(StubError.network), .unavailable)

        let account = StubAccountService()
        account.withdrawHandler = { pw in
            switch pw {
            case "wrong": return .wrongPassword
            case "blocked": return .blockedByReservation
            case "down": return .unavailable
            default: return .accepted
            }
        }
        account.changePasswordHandler = { _, new in
            if new == "same" {
                throw APIError(kind: .server, status: 400, body: APIErrorBody(code: "SAME_AS_CURRENT_PASSWORD", message: "현재 비밀번호와 다른 비밀번호를 써 주세요"))
            }
        }

        let vm = AccountInfoViewModel(profile: CommonMyProfile.blank(role: .creator), service: account)
        await vm.changePassword(current: "old", new: "same")
        XCTAssertEqual(vm.passwordError, "현재 비밀번호와 다른 비밀번호를 써 주세요")
        vm.clearPasswordError()
        XCTAssertNil(vm.passwordError)

        await vm.withdraw(password: "wrong")
        XCTAssertEqual(vm.event, .withdrawWrongPassword)
        vm.consumeEvent()

        await vm.withdraw(password: "blocked")
        XCTAssertEqual(vm.event, .withdrawBlocked)
        vm.consumeEvent()

        await vm.withdraw(password: "down")
        XCTAssertEqual(vm.event, .withdrawUnavailable)
        vm.consumeEvent()

        await vm.withdraw(password: "ok")
        XCTAssertEqual(vm.event, .withdrawn)
    }

    func testProfilePhotoToneAndLimitsAndNotificationFreshness() async throws {
        XCTAssertEqual(ProfileViewModel.photoResultTone(ProfileViewModel.photoChanged), .success)
        XCTAssertEqual(ProfileViewModel.photoResultTone(ProfileViewModel.photoRemoved), .success)
        XCTAssertEqual(ProfileViewModel.photoResultTone(ProfileViewModel.photoLimits), .error)
        XCTAssertEqual(ProfileViewModel.photoResultTone(ProfileViewModel.photoChangeFailed), .error)
        XCTAssertEqual(ProfileViewModel.photoResultTone(ProfileViewModel.photoRemoveFailed), .error)
        XCTAssertEqual(ProfileViewModel.photoResultTone("기타 오류"), .error)

        let account = StubAccountService()
        account.uploadProfileImageHandler = { _, _ in
            throw APIError(kind: .server, status: 413, body: APIErrorBody(code: "FILE_TOO_LARGE"))
        }

        let profileVm = ProfileViewModel(profile: CommonMyProfile.blank(role: .creator), service: account)
        var toastText: String?
        await profileVm.changePhoto(Data([1, 2])) { toastText = $0 }
        XCTAssertEqual(toastText, ProfileViewModel.photoLimits)
        XCTAssertEqual(ProfileViewModel.photoResultTone(toastText ?? ""), .error)

        // SettingsViewModel: refuses PUT before initial GET lands, and sends all 8 server fields afterwards.
        var updateCalls = 0
        var sentBodies: [CommonNotificationSettings] = []
        account.fetchNotificationsHandler = {
            CommonNotificationSettings(
                push: false,
                chat: true,
                activity: false,
                favoriteSpace: true,
                marketing: false,
                dndEnabled: true,
                dndStartHour: 23,
                dndEndHour: 7
            )
        }
        account.updateNotificationsHandler = { body in
            updateCalls += 1
            sentBodies.append(body)
            return body
        }

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try Data(repeating: 0xAA, count: 2048).write(to: tempDir.appendingPathComponent("cache.bin"))

        let settingsVm = SettingsViewModel(
            profile: CommonMyProfile.blank(role: .creator),
            service: account,
            themeStore: ThemeModeStore(defaults: UserDefaults(suiteName: UUID().uuidString)!),
            cacheDirectory: tempDir,
            urlCache: URLCache(memoryCapacity: 0, diskCapacity: 0, directory: nil)
        )
        XCTAssertGreaterThanOrEqual(settingsVm.cacheBytes, 2048)

        // Before refreshNotificationSettings(), settingsFresh is false -> update refuses PUT and refreshes.
        await settingsVm.updateNotification { s in
            var copy = s
            copy.marketing = true
            return copy
        }
        XCTAssertEqual(updateCalls, 0)
        XCTAssertEqual(settingsVm.message, SettingsViewModel.notificationSaveFailed)
        XCTAssertTrue(settingsVm.settingsFresh)

        // Now toggling marketing sends all 8 server fields without overwriting unread server values.
        await settingsVm.updateNotification { s in
            var copy = s
            copy.marketing = true
            return copy
        }
        XCTAssertEqual(updateCalls, 1)
        XCTAssertEqual(sentBodies.first, CommonNotificationSettings(
            push: false,
            chat: true,
            activity: false,
            favoriteSpace: true,
            marketing: true,
            dndEnabled: true,
            dndStartHour: 23,
            dndEndHour: 7
        ))

        await settingsVm.clearCache()
        XCTAssertEqual(settingsVm.cacheBytes, 0)
    }

    func testServerBlockListStoreTTLRetainsPreviousOnFailureAndResetsOnScopeChange() async {
        final class ClockBox: @unchecked Sendable {
            var now = Date(timeIntervalSince1970: 1000)
        }
        let clock = ClockBox()
        let backend = StubBlockBackend()
        let store = ServerBlockListStore(backend: backend, ttlSeconds: 60, now: { clock.now })

        let initial = await store.refreshIds()
        XCTAssertEqual(initial, [7])
        XCTAssertEqual(backend.requests.count, 1)

        // Within 60s TTL -> uses cache.
        clock.now.addTimeInterval(59)
        let cached = await store.refreshIds()
        XCTAssertEqual(cached, [7])
        XCTAssertEqual(backend.requests.count, 1)

        // Past 60s TTL + failure -> retains previous IDs.
        clock.now.addTimeInterval(2)
        backend.pageHandler = { _ in throw StubError.network }
        let retained = await store.refreshIds()
        XCTAssertEqual(retained, [7])
        XCTAssertEqual(backend.requests.count, 2)

        // Later success updates cache.
        backend.pageHandler = { _ in
            Page(content: [BlockedMemberDTO(id: 9, name: "아무개")], page: 0, size: 100, totalElements: 1, totalPages: 1, hasNext: false)
        }
        let refreshed = await store.refreshIds()
        XCTAssertEqual(refreshed, [9])

        // Scope change resets cache.
        backend.scope = 2
        backend.pageHandler = { _ in
            Page(content: [BlockedMemberDTO(id: 12, name: "새유저")], page: 0, size: 100, totalElements: 1, totalPages: 1, hasNext: false)
        }
        let nextScopeIds = await store.refreshIds()
        XCTAssertEqual(nextScopeIds, [12])

        await store.clear()
        let emptyAfterClear = await store.blockedIds()
        XCTAssertTrue(emptyAfterClear.isEmpty)
    }

    func testPhotoRecordSequentialClearAndErrorMappingAndDelete() async {
        var sentPhases: [(ActivityPhotoPhase, Int)] = []
        var failAfter = true
        let service = StubPhotoRecordService()
        service.listHandler = { _ in
            (1...8).map {
                RecordedPhoto(
                    id: Int64($0),
                    phase: .before,
                    url: URL(string: "https://cdn.example.com/\($0).jpg")!,
                    uploaderName: "나",
                    createdAt: "2026.11.01"
                )
            }
        }
        service.uploadHandler = { _, phase, photos in
            sentPhases.append((phase, photos.count))
            if phase == .after && failAfter {
                throw APIError(kind: .server, status: 409, body: APIErrorBody(code: "ACTIVITY_PHOTO_NOT_ALLOWED"))
            }
        }
        service.deleteHandler = { _, _ in
            throw APIError(kind: .server, status: 403, body: APIErrorBody(code: "NOT_PHOTO_UPLOADER"))
        }

        let vm = PhotoRecordViewModel(applicationId: "7", service: service)
        await vm.loadUploaded()
        XCTAssertEqual(vm.uploadedBefore.count, 8)

        // Adding 3 photos caps at 10 total (2 remaining room).
        vm.add([
            LocalPickedPhoto(id: "b1", data: Data([1])),
            LocalPickedPhoto(id: "b2", data: Data([2])),
            LocalPickedPhoto(id: "b3", data: Data([3])),
        ])
        XCTAssertEqual(vm.before.count, 2)
        XCTAssertEqual(vm.currentTotalCount, 10)

        vm.selectTab(1)
        vm.add([LocalPickedPhoto(id: "a1", data: Data([4]))])

        await vm.save()
        XCTAssertEqual(vm.phase, .failed)
        // BEFORE was cleared immediately on success, AFTER remains for retry.
        XCTAssertTrue(vm.before.isEmpty)
        XCTAssertEqual(vm.after.map(\.id), ["a1"])
        XCTAssertTrue(vm.errorMessage?.contains("이용 전 사진") == true)

        failAfter = false
        await vm.save()
        XCTAssertEqual(vm.phase, .saved)
        XCTAssertTrue(vm.after.isEmpty)
        XCTAssertEqual(sentPhases.count, 3)
        XCTAssertEqual(sentPhases[0].0, .before)
        XCTAssertEqual(sentPhases[1].0, .after)
        XCTAssertEqual(sentPhases[2].0, .after)

        await vm.deleteUploaded(photoId: 1)
        XCTAssertEqual(vm.errorMessage, "본인이 올린 사진만 삭제할 수 있어요.")

        XCTAssertTrue(
            PhotoRecordViewModel.photoUploadErrorMessage(
                APIError(kind: .server, status: 409, body: APIErrorBody(code: "ACTIVITY_PHOTO_LIMIT_EXCEEDED"))
            ).contains("최대 10장")
        )
        XCTAssertTrue(
            PhotoRecordViewModel.photoUploadErrorMessage(
                APIError(kind: .server, status: 413, body: APIErrorBody(code: "FILE_TOO_LARGE"))
            ).contains("10MB 이하")
        )
        XCTAssertTrue(
            PhotoRecordViewModel.photoUploadErrorMessage(
                APIError(kind: .http, status: 401)
            ).contains("다시 올리기")
        )
    }
}
