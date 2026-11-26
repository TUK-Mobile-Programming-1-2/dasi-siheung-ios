import SwiftUI

struct ProviderSpacesView: View {
    let model: ProviderModel
    let openRequests: (Int64?) -> Void

    private enum Filter: String, CaseIterable {
        case all = "전체", published = "공개 중", review = "검수 중", requests = "대기 신청"
    }

    @State private var filter = Filter.all
    @State private var confirmation: ProviderSpaceSummaryResponse?

    private var pending: [ApplicationSummaryDTO] { model.requests.filter { $0.status == "PENDING" } }
    private var published: [ProviderSpaceSummaryResponse] { model.spaces.filter { $0.status == "PUBLISHED" } }
    private var inReview: [ProviderSpaceSummaryResponse] {
        model.spaces.filter { ProviderSpaceStatus(rawValue: $0.status)?.inReview == true }
    }
    private var filtered: [ProviderSpaceSummaryResponse] {
        switch filter {
        case .all, .requests: model.spaces
        case .published: published
        case .review: inReview
        }
    }

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal) {
                    HStack {
                        filterButton(.all, model.spaces.count)
                        filterButton(.published, published.count)
                        filterButton(.review, inReview.count)
                        filterButton(.requests, pending.count)
                    }
                }.scrollIndicators(.hidden)
                Button { model.push(.reviews(nil)) } label: {
                    HStack {
                        Label("받은 후기", systemImage: "star.bubble")
                        Spacer()
                        if let count = model.reviewCount, count > 0 {
                            Text("\(count)").font(.caption.bold()).padding(6).background(DsColor.pointTint, in: Capsule())
                                .accessibilityLabel("미답변 후기 \(count)개")
                        }
                    }
                }
            }
            ProviderListFeedback(model: model)
            if filter == .requests {
                if pending.isEmpty && model.loaded {
                    ContentUnavailableView("검토할 신청이 없어요", systemImage: "tray")
                }
                ForEach(model.spaces, id: \.id) { space in
                    let rows = pending.filter { $0.spaceId == space.id }
                    if !rows.isEmpty {
                        Section(space.title ?? "이름 없는 공간") {
                            ForEach(rows, id: \.id) { row in
                                Button { model.push(.review(row.id)) } label: {
                                    ProviderRequestRow(row: row, headcount: model.heads[row.id])
                                }.buttonStyle(.plain)
                            }
                            Button("이 공간의 받은 신청") { openRequests(space.id) }
                        }
                    }
                }
            } else {
                if filtered.isEmpty && model.loaded {
                    ContentUnavailableView("표시할 공간이 없어요", systemImage: "building.2")
                }
                ForEach(filtered, id: \.id) { space in spaceCard(space) }
            }
        }
        .disabled(model.submitting)
        .task { await model.load() }
        .task(id: filter == .requests ? model.listVersion : nil) {
            if filter == .requests { await model.loadHeads() }
        }
        .refreshable { await model.load() }
        .confirmationDialog(confirmation.flatMap { ProviderSpaceStatus(rawValue: $0.status)?.action } ?? "공간 상태 변경",
                            isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
                            titleVisibility: .visible, presenting: confirmation) { space in
            if let label = ProviderSpaceStatus(rawValue: space.status)?.action {
                Button(label) { Task { await model.changeStatus(space) } }
            }
        }
    }

    private func filterButton(_ value: Filter, _ count: Int) -> some View {
        Button("\(value.rawValue) \(count)") { filter = value }
            .buttonStyle(.bordered)
            .tint(filter == value ? DsColor.point : .secondary)
            .accessibilityAddTraits(filter == value ? .isSelected : [])
    }

    private func spaceCard(_ space: ProviderSpaceSummaryResponse) -> some View {
        let status = ProviderSpaceStatus(rawValue: space.status)
        return VStack(alignment: .leading, spacing: 10) {
            Button { model.push(.spaceInfo(space.id)) } label: {
                HStack(alignment: .top) {
                    AsyncImage(url: ExploreFormat.media(space.thumbnailUrl)) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() }
                        else { Image(systemName: "building.2").frame(maxWidth: .infinity, maxHeight: .infinity) }
                    }.frame(width: 76, height: 62).background(.quaternary).clipShape(.rect(cornerRadius: 8))
                    VStack(alignment: .leading) {
                        Text(status?.title ?? "알 수 없는 상태").font(.caption).foregroundStyle(DsColor.point)
                        Text(space.title ?? "이름 없는 공간").font(.headline)
                        Text("\(ExploreFormat.won(space.dailyPrice)) / 일 · 사진 \(space.photoCount)장 · 증빙 \(space.proofCount)건")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if status == .revision || status == .onHold, let reason = space.reviewComment, !reason.trimmed.isEmpty {
                Label(reason, systemImage: "exclamationmark.circle").font(.subheadline)
            }
            HStack {
                Button("받은 신청 \(pending.filter { $0.spaceId == space.id }.count)") { openRequests(space.id) }
                Button("후기") { model.push(.reviews(space.id)) }
                Spacer()
                if let action = status?.action { Button(action) { confirmation = space } }
            }.buttonStyle(.borderless).font(.caption)
        }.padding(.vertical, 6)
    }
}

struct ProviderListFeedback: View {
    let model: ProviderModel
    var body: some View {
        if let error = model.listError {
            Section {
                Label(model.loaded ? "목록이 최신 상태가 아니에요" : error, systemImage: "exclamationmark.arrow.trianglehead.counterclockwise")
                Button("다시 읽기") { Task { await model.load() } }
            }
        } else if !model.loaded {
            ProgressView("불러오는 중")
        }
    }
}

struct ProviderSpaceInfoView: View {
    let model: ProviderModel
    let id: Int64
    @State private var space: ProviderSpaceResponse?
    @State private var error: String?
    @State private var retry = 0

    var body: some View {
        List {
            if let space {
                Section {
                    Text(space.title ?? "이름 없는 공간").font(.title2.bold())
                    Text(ProviderSpaceStatus(rawValue: space.status)?.title ?? "알 수 없는 상태")
                    if let reason = space.reviewComment { Text(reason).foregroundStyle(.secondary) }
                    ProviderSpacePhotoStrip(photos: space.photos)
                    Text([space.address, space.buildingName, space.unitNumber].compactMap { $0 }.joined(separator: " "))
                    if let area = space.areaSqm { LabeledContent("전용 면적", value: "\(area)㎡") }
                    if let capacity = space.maxCapacity { LabeledContent("최대 수용 인원", value: "\(capacity)명") }
                    LabeledContent("1일 이용료", value: ExploreFormat.won(space.dailyPrice))
                    LabeledContent("가격 협의", value: space.priceNegotiable ? "가능" : "불가")
                }
                Section("공간 소개") { Text(ProviderDraft(space).description) }
                if let rules = space.rules, !rules.isEmpty { Section("이용 수칙") { Text(rules) } }
                if !space.facilities.isEmpty || !space.activityTypes.isEmpty || !space.equipment.isEmpty {
                    Section("시설·활동·비품") {
                        if !space.facilities.isEmpty {
                            Text(space.facilities.map { ExploreFormat.facilities[$0] ?? $0 }.joined(separator: ", "))
                        }
                        if !space.activityTypes.isEmpty {
                            Text(space.activityTypes.map { ExploreActivity(rawValue: $0)?.label ?? $0 }.joined(separator: ", "))
                        }
                        ForEach(Array(space.equipment.enumerated()), id: \.offset) { _, item in
                            LabeledContent(item.name, value: "\(item.quantity)개")
                        }
                    }
                }
                Section("이용 가능 날짜") {
                    let ranges = ProviderRules.dateRanges(space.availableDates)
                    if ranges.isEmpty { Text("선택한 날짜가 없어요") }
                    ForEach(ranges, id: \.self) { Text(ProviderRules.dateLabel($0)) }
                }
                Section("제공 권한 증빙") {
                    ForEach(space.proofs, id: \.id) { proof in
                        Text(ProviderDraft.proofChoices.first { $0.code == proof.proofType }?.label ?? "증빙 파일")
                    }
                    Button("받은 후기") { model.push(.reviews(id)) }
                }
            } else if let error {
                Text(error)
                Button("다시 시도") { retry += 1 }
            } else { ProgressView("불러오는 중") }
        }
        .navigationTitle("공간 상세")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let space { Button("수정") { model.edit(space) } }
            }
        }
        .task(id: retry) { await load() }
        .task(id: model.revision) { if space != nil { await load() } }
    }

    private func load() async {
        do {
            let result = try await model.api.send(Endpoints.providerSpace(spaceId: id))
            try Task.checkCancellation()
            space = result
            error = nil
        } catch {
            if !Task.isCancelled { self.error = ProviderRules.message(error) }
        }
    }
}

struct ProviderSpacePhotoStrip: View {
    let photos: [SpacePhotoDTO]
    @State private var image: URL?

    var body: some View {
        if !photos.isEmpty {
            ScrollView(.horizontal) {
                HStack {
                    ForEach(photos, id: \.id) { photo in
                        Button { image = ExploreFormat.media(photo.url) } label: {
                            ExplorePhoto(url: ExploreFormat.media(photo.url)).frame(width: 124, height: 90)
                                .clipShape(.rect(cornerRadius: 8))
                        }.buttonStyle(.plain).accessibilityLabel("현장 사진")
                    }
                }
            }
            .sheet(isPresented: Binding(get: { image != nil }, set: { if !$0 { image = nil } })) {
                if let image {
                    let urls = photos.compactMap { ExploreFormat.media($0.url) }
                    PhotoViewer(urls: urls, index: urls.firstIndex(of: image) ?? 0)
                }
            }
        }
    }
}
