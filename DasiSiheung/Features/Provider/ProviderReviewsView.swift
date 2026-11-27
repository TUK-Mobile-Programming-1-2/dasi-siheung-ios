import SwiftUI

struct ProviderReviewsView: View {
    let model: ProviderModel
    let spaceID: Int64?

    @State private var reviews: [ReviewDTO] = []
    @State private var onlyUnreplied = false
    @State private var effectiveSpaceID: Int64?
    @State private var filter: Int64?
    @State private var error: String?
    @State private var loaded = false
    @State private var generation = 0
    @State private var displayedSpace: Int64?
    @State private var displayedUnreplied = false

    init(model: ProviderModel, spaceID: Int64?) {
        self.model = model
        self.spaceID = spaceID
        self._effectiveSpaceID = State(initialValue: spaceID)
    }

    private var selectedSpaceTitle: String {
        guard let effectiveSpaceID else { return "선택한 공간" }
        return model.spaces.first { $0.id == effectiveSpaceID }?.title
            ?? reviews.first(where: { $0.spaceId == effectiveSpaceID })?.spaceTitle
            ?? "선택한 공간"
    }

    private func chipLabel(for space: ProviderSpaceSummaryResponse, duplicates: [String: Int]) -> String {
        let base = space.title?.trimmed.isEmpty == false ? space.title! : "이름 없는 공간"
        return (duplicates[base] ?? 0) > 1 ? "\(base) (#\(space.id))" : base
    }

    var body: some View {
        let titleCounts = Dictionary(
            model.spaces.map { (($0.title?.trimmed.isEmpty == false ? $0.title! : "이름 없는 공간"), 1) },
            uniquingKeysWith: +
        )

        VStack(spacing: 0) {
            if effectiveSpaceID != nil {
                HStack(spacing: DsSpace.sm) {
                    Text("\(selectedSpaceTitle)의 후기만 보고 있어요")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("전체 후기 보기") {
                        effectiveSpaceID = nil
                        filter = nil
                    }
                    .dsTypography(DsType.captionBold)
                    .foregroundStyle(DsColor.pointText)
                    .frame(minHeight: 36)
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 8)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DsSpace.sm) {
                    DsChip("답글 대기만", selected: onlyUnreplied) {
                        onlyUnreplied.toggle()
                    }
                    if effectiveSpaceID == nil && model.spaces.count > 1 {
                        DsChip("전체 공간", selected: filter == nil) {
                            filter = nil
                        }
                        ForEach(model.spaces, id: \.id) { space in
                            DsChip(chipLabel(for: space, duplicates: titleCounts), selected: filter == space.id) {
                                filter = (filter == space.id) ? nil : space.id
                            }
                        }
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 10)
            }

            ScrollView {
                if let error {
                    DsErrorState(message: error, onRetry: { Task { await load() } })
                        .padding(.horizontal, DsSpace.gutter)
                        .padding(.vertical, 48)
                } else if !loaded {
                    VStack(spacing: 12) {
                        DsSpinner(size: 28, color: DsColor.point)
                        Text("후기를 불러오는 중")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 64)
                } else if reviews.isEmpty {
                    DsStatusBody(
                        icon: .star,
                        tint: DsColor.textSub,
                        background: DsColor.surface,
                        title: "받은 후기가 없어요",
                        message: onlyUnreplied
                            ? "답글을 기다리는 후기가 없어요."
                            : "이용을 마친 창작자가 후기를 남기면 이곳에 표시돼요."
                    )
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.vertical, 32)
                } else {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(reviews, id: \.id) { review in
                            VStack(alignment: .leading, spacing: 12) {
                                ProviderReviewContent(review: review)
                                DsCompactButton(review.reply == nil ? "답글 쓰기" : "답글 수정") {
                                    model.push(.reply(review.id))
                                }
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))
                        }
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.vertical, 12)
                }
            }
            .dsScrollEdgeEffect(.all)
            .refreshable { await load() }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("받은 후기")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Read(space: effectiveSpaceID ?? filter, unreplied: onlyUnreplied, revision: model.revision)) { await load() }
    }

    private struct Read: Equatable {
        let space: Int64?
        let unreplied: Bool
        let revision: Int
    }

    private func load() async {
        generation += 1
        let ticket = generation
        let id = effectiveSpaceID ?? filter
        let unreplied = onlyUnreplied
        let replied: Bool? = unreplied ? false : nil
        if displayedSpace != id || displayedUnreplied != unreplied {
            reviews = []
            loaded = false
            error = nil
        }
        do {
            let result = try await model.api.all(id: \ReviewDTO.id) {
                Endpoints.providerReviews(replied: replied, spaceId: id, page: $0, size: $1)
            }
            try Task.checkCancellation()
            guard ticket == generation else { return }
            reviews = result
            displayedSpace = id
            displayedUnreplied = unreplied
            error = nil
            loaded = true
        } catch {
            if !Task.isCancelled, ticket == generation { self.error = ProviderRules.message(error) }
        }
    }
}

private struct ProviderReviewContent: View {
    let review: ReviewDTO

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(review.spaceTitle)
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 3) {
                    DsIcon(.starFill, size: 14, color: DsColor.star)
                    Text("\(review.rating)/5")
                        .dsTypography(DsType.captionBold)
                        .foregroundStyle(DsColor.text)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("별점 \(review.rating)점")
            }

            HStack(spacing: 6) {
                Text(review.reviewerName)
                    .dsTypography(DsType.captionStrong)
                    .foregroundStyle(DsColor.textSub)
                let ago = ExploreDate.ago(review.createdAt)
                if !ago.isEmpty {
                    Text("· \(ago)")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            }

            Text(review.content)
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.text)

            if let reply = review.reply {
                VStack(alignment: .leading, spacing: 4) {
                    Text("제공자 답글")
                        .dsTypography(DsType.captionBold)
                        .foregroundStyle(DsColor.pointText)
                    Text(reply)
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.text)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DsColor.surfaceRaised, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                .overlay {
                    RoundedRectangle(cornerRadius: DsRadius.sm)
                        .strokeBorder(DsColor.line, lineWidth: 1)
                }
            }
        }
    }
}

struct ProviderReplyView: View {
    let model: ProviderModel
    let id: Int64

    @State private var outcomeUnknown: Bool
    @State private var review: ReviewDTO?
    @State private var reply = ""
    @State private var initializedReply = false
    @State private var submittedContent: String?
    @State private var error: String?
    @State private var retry = 0
    @State private var checking = false

    init(model: ProviderModel, id: Int64) {
        self.model = model
        self.id = id
        _outcomeUnknown = State(initialValue: model.file.hasPendingReply(id))
    }

    private var showsSaveBar: Bool {
        review != nil && !outcomeUnknown
    }

    private var screenTitle: String {
        review?.reply == nil ? "답글 작성" : "답글 수정"
    }

    var body: some View {
        Group {
            if showsSaveBar {
                DsSubScreen(title: screenTitle, bottomBar: {
                    DsPrimaryButton("답글 저장", enabled: !(model.submitting || checking), loading: model.submitting) {
                        Task { await submit() }
                    }
                }) {
                    replyBody
                }
            } else {
                DsSubScreen(title: screenTitle) {
                    replyBody
                }
            }
        }
        .disabled(model.submitting || checking)
        .task(id: retry) { await load() }
    }

    private var replyBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let review {
                ProviderReviewContent(review: review)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))
            }

            if outcomeUnknown {
                VStack(alignment: .leading, spacing: 12) {
                    DsInfoNote("답글 처리 결과를 확인하지 못했어요. 후기를 다시 읽어 답글이 등록됐는지 확인해 주세요")
                    DsButton("후기 다시 읽기", style: .secondary, enabled: !checking && !model.submitting) {
                        retry += 1
                    }
                    if review != nil, !checking {
                        DsButton("반영되지 않았어요", style: .ghost, enabled: !model.submitting) {
                            do { try setPending(false); error = nil }
                            catch { self.error = "답글 상태를 저장하지 못했어요" }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))
            } else if review != nil {
                DsInputField(
                    text: $reply,
                    label: "답글",
                    placeholder: "후기에 대한 감사의 말이나 안내를 적어 주세요",
                    helper: "\(reply.trimmed.utf16.count) / 500",
                    singleLine: false,
                    minHeight: 120
                )
            } else if !checking {
                DsButton("후기 다시 읽기", style: .secondary) {
                    retry += 1
                }
            }

            if checking && !model.submitting {
                HStack {
                    Spacer()
                    DsSpinner(size: 24, color: DsColor.point)
                    Spacer()
                }
                .padding(.vertical, 16)
            }

            if let error {
                Text(error)
                    .dsTypography(DsType.captionMedium)
                    .foregroundStyle(DsColor.danger)
            }
        }
        .padding(.vertical, 20)
    }

    private func load() async {
        checking = true
        defer { checking = false }
        let space = review?.spaceId
        do {
            let reviews = try await model.api.all(id: \ReviewDTO.id) { Endpoints.providerReviews(spaceId: space, page: $0, size: $1) }
            try Task.checkCancellation()
            guard let current = reviews.first(where: { $0.id == id }) else { throw ExploreFailure("후기를 찾을 수 없어요") }
            review = current
            if !initializedReply {
                reply = current.reply ?? ""
                initializedReply = true
            }
            if outcomeUnknown {
                if let expected = submittedContent, current.reply?.trimmed == expected {
                    try setPending(false)
                } else if submittedContent == nil && current.reply != nil && reply.trimmed == current.reply?.trimmed {
                    try setPending(false)
                }
            }
            error = nil
        } catch {
            if !Task.isCancelled {
                review = nil
                self.error = ProviderRules.message(error)
            }
        }
    }

    private func submit() async {
        guard !model.submitting, !outcomeUnknown, review != nil else { return }
        let content = reply.trimmed
        guard !content.isEmpty else { error = "답글을 입력해 주세요"; return }
        guard content.utf16.count <= 500 else { error = "답글은 500자까지 쓸 수 있어요"; return }
        submittedContent = content
        model.submitting = true
        defer { model.submitting = false }
        do { try setPending(true) }
        catch { self.error = "답글 상태를 저장하지 못했어요"; return }
        do {
            let updated = try await model.api.send(Endpoints.replyToReview(reviewId: id, body: ReviewReplyRequest(content: content)))
            guard updated.id == id, updated.reply != nil else { throw APIError(kind: .invalidResponse) }
            self.review = updated
            try setPending(false)
            model.show("답글을 저장했어요")
            model.stack.removeLast()
            await model.load()
        } catch {
            if ProviderRules.refused(error), await model.api.client.snapshot == model.api.owner { try? setPending(false) }
            if outcomeUnknown {
                await load()
                if self.review?.reply?.trimmed == content {
                    try? setPending(false)
                    model.show("등록된 답글을 확인했어요")
                    return
                }
            }
            self.error = outcomeUnknown ? "답글 처리 결과를 확인하지 못했어요. 목록을 새로 확인해 주세요" : ProviderRules.message(error, mutation: true)
        }
    }

    private func setPending(_ pending: Bool) throws {
        try model.file.setPendingReply(pending, id: id)
        outcomeUnknown = pending
    }
}
