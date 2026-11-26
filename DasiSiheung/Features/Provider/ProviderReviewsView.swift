import SwiftUI

struct ProviderReviewsView: View {
    let model: ProviderModel
    let spaceID: Int64?

    @State private var reviews: [ReviewDTO] = []
    @State private var onlyUnreplied = false
    @State private var filter: Int64?
    @State private var error: String?
    @State private var loaded = false
    @State private var generation = 0
    @State private var displayedSpace: Int64?
    @State private var displayedUnreplied = false

    var body: some View {
        List {
            Section {
                if spaceID == nil {
                    Picker("공간", selection: $filter) {
                        Text("모든 공간").tag(nil as Int64?)
                        ForEach(model.spaces, id: \.id) { space in
                            Text(space.title ?? "이름 없는 공간").tag(Optional(space.id))
                        }
                    }
                }
                Toggle("답글 대기만 보기", isOn: $onlyUnreplied)
            }
            if let error {
                Text(error)
                Button("다시 읽기") { Task { await load() } }
            } else if !loaded { ProgressView("후기를 불러오는 중") }
            else if reviews.isEmpty { ContentUnavailableView("받은 후기가 없어요", systemImage: "star.bubble") }
            ForEach(reviews, id: \.id) { review in
                Section {
                    ProviderReviewContent(review: review)
                    if review.reply == nil {
                        Button("답글 작성") { model.push(.reply(review.id)) }
                    }
                }
            }
        }
        .navigationTitle("받은 후기")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Read(space: spaceID ?? filter, unreplied: onlyUnreplied, revision: model.revision)) { await load() }
        .refreshable { await load() }
    }

    private struct Read: Equatable {
        let space: Int64?
        let unreplied: Bool
        let revision: Int
    }

    private func load() async {
        generation += 1
        let ticket = generation
        let id = spaceID ?? filter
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
        VStack(alignment: .leading, spacing: 7) {
            Text(review.spaceTitle).font(.headline)
            Text("\(review.reviewerName) · 별점 \(review.rating)/5").font(.subheadline)
            Text(review.content)
            if let reply = review.reply {
                Text("제공자 답글").font(.caption.bold()).foregroundStyle(DsColor.point)
                Text(reply)
            }
        }.padding(.vertical, 4)
    }
}

struct ProviderReplyView: View {
    let model: ProviderModel
    let id: Int64

    @State private var outcomeUnknown: Bool
    @State private var review: ReviewDTO?
    @State private var reply = ""
    @State private var error: String?
    @State private var retry = 0
    @State private var checking = false

    init(model: ProviderModel, id: Int64) {
        self.model = model
        self.id = id
        _outcomeUnknown = State(initialValue: model.file.hasPendingReply(id))
    }

    var body: some View {
        Form {
            if let review {
                Section { ProviderReviewContent(review: review) }
            }
            if review?.reply == nil {
                if outcomeUnknown {
                    Text("답글 처리 결과를 확인하지 못했어요. 후기를 다시 읽어 답글이 등록됐는지 확인해 주세요")
                    Button("후기 다시 읽기") { retry += 1 }
                    if review != nil, !checking {
                        Button("반영되지 않았어요") {
                            do { try setPending(false); error = nil }
                            catch { self.error = "답글 상태를 저장하지 못했어요" }
                        }
                    }
                } else if review != nil {
                    TextField("답글", text: $reply, axis: .vertical).lineLimit(4...10)
                    Text("\(reply.trimmed.utf16.count) / 500").font(.caption)
                    Button("답글 저장") { Task { await submit() } }
                } else if !checking {
                    Button("후기 다시 읽기") { retry += 1 }
                }
            }
            if checking || model.submitting { ProgressView() }
            if let error { Text(error).foregroundStyle(DsColor.danger) }
        }
        .disabled(model.submitting || checking)
        .navigationTitle("답글 작성")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: retry) { await load() }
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
            if current.reply != nil { try setPending(false) }
            error = nil
        } catch {
            if !Task.isCancelled {
                review = nil
                self.error = ProviderRules.message(error)
            }
        }
    }

    private func submit() async {
        guard !model.submitting, !outcomeUnknown, let review, review.reply == nil else { return }
        let content = reply.trimmed
        guard !content.isEmpty else { error = "답글을 입력해 주세요"; return }
        guard content.utf16.count <= 500 else { error = "답글은 500자까지 쓸 수 있어요"; return }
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
                if self.review?.reply != nil {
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
