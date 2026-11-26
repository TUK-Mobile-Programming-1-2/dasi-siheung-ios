import PhotosUI
import SwiftUI

struct ExploreSpaceDetail: View {
    @Environment(ExploreState.self) private var state
    let id: Int64
    var body: some View {
        RemoteExploreContent(load: {
            do {
                let detail = try await state.api.send(Endpoints.space(id: id))
                guard detail.isOpen else { throw ExploreFailure("현재 신청을 받을 수 없는 공간이에요.") }
                try Task.checkCancellation()
                state.setFavorite(detail.id, detail.favorited)
                return detail
            } catch let failure as APIError where [403, 404].contains(failure.status ?? 0) && failure.body?.code != nil
            {
                throw ExploreFailure("공개가 중단되었거나 없는 공간이에요.")
            }
        }) { detail in SpaceDetailBody(space: detail) }
        .navigationTitle("공간 상세").navigationBarTitleDisplayMode(.inline)
    }
}

private enum DetailSheet: String, Identifiable {
    case dates, photos, report
    var id: Self { self }
}

private struct SpaceDetailBody: View {
    @Environment(ExploreState.self) private var state
    let space: SpaceDetailDTO
    @State private var sheet: DetailSheet?
    @State private var photo = 0
    @State private var dates: RentalPeriod?
    var urls: [URL] { space.photos.sorted { $0.sortOrder < $1.sortOrder }.compactMap { ExploreFormat.media($0.url) } }
    private var latest: Date { ExploreDate.calendar.date(byAdding: .month, value: 6, to: ExploreDate.today)! }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !urls.isEmpty {
                    TabView(selection: $photo) {
                        ForEach(urls.indices, id: \.self) { i in
                            Button {
                                sheet = .photos
                            } label: {
                                ExplorePhoto(url: urls[i]).frame(maxWidth: .infinity).clipped()
                            }.tag(i).accessibilityLabel("공간 사진 \(i + 1) 확대")
                        }
                    }.frame(height: 235).tabViewStyle(.page).clipShape(RoundedRectangle(cornerRadius: 16))
                }
                Text(ExploreRegion(server: space.region).label).font(.caption.bold()).foregroundStyle(DsColor.pointText)
                Text(space.title).font(.title.bold())
                Label(space.fullAddress, systemImage: "mappin")
                Text(space.description)
                if let rules = space.rules, !rules.isEmpty {
                    Text("이용 안내").font(.headline)
                    Text(rules)
                }
                Divider()
                Text("이용 요금").font(.headline)
                Text(ExploreFormat.price(space.dailyPrice) + (space.dailyPrice > 0 ? " / 일" : "")).font(.title3.bold())
                Button {
                    sheet = .dates
                } label: {
                    Label(dates?.short ?? "이용 기간 선택", systemImage: "calendar")
                }
                if let dates, space.dailyPrice > 0 {
                    LabeledContent(
                        "\(ExploreFormat.won(space.dailyPrice)) × \(dates.days)일",
                        value: ExploreFormat.won(space.dailyPrice * dates.days))
                }
                NavigationLink {
                    SpaceEquipment(space: space)
                } label: {
                    Label("시설·비품", systemImage: "list.bullet")
                }
                NavigationLink {
                    SpaceReviews(spaceID: space.id)
                } label: {
                    Label("후기 \(space.reviewCount)개", systemImage: "star")
                }
                Button("공간 신고") { sheet = .report }.font(.footnote)
            }.padding()
        }
        .toolbar {
            Button {
                Task { await state.toggleFavorite(space.id) }
            } label: {
                Image(systemName: state.favorites.contains(space.id) ? "heart.fill" : "heart")
            }.disabled(state.favoriteBusy.contains(space.id)).accessibilityLabel("찜 전환")
            if let url = ExploreFormat.shareURL(space.id) {
                ShareLink(item: url, message: Text(ExploreFormat.shareText(space))) {
                    Label("공유", systemImage: "square.and.arrow.up")
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Button("채팅하기") { state.push(.chat(.space(space.id))) }.buttonStyle(.bordered)
                Button("이용 신청") { state.push(.apply(space.id)) }.buttonStyle(.borderedProminent)
            }.padding(8).frame(maxWidth: .infinity).background(.regularMaterial)
        }
        .task(id: space.id) {
            if dates == nil, state.dates.valid(latest: latest, available: space.openDays) { dates = state.dates }
        }
        .sheet(item: $sheet) { current in
            switch current {
            case .dates:
                ExploreCalendar(period: dates, latest: latest, available: space.openDays) {
                    dates = $0
                    state.setDates($0)
                }
            case .photos: PhotoViewer(urls: urls, index: photo).presentationDetents([.large])
            case .report: ExploreReport(target: "SPACE", id: space.id)
            }
        }
    }
}

private struct SpaceEquipment: View {
    let space: SpaceDetailDTO
    var body: some View {
        List {
            Section("시설") {
                if space.facilities.isEmpty { Text("등록된 시설이 없어요") }
                ForEach(space.facilities, id: \.self) { Text(ExploreFormat.facilities[$0] ?? $0) }
            }
            Section("비품") {
                if space.equipment.isEmpty { Text("등록된 비품이 없어요") }
                ForEach(space.equipment.indices, id: \.self) { index in
                    LabeledContent(space.equipment[index].name, value: "\(space.equipment[index].quantity)개")
                }
            }
        }.navigationTitle("시설·비품")
    }
}

private struct SpaceReviews: View {
    @Environment(ExploreState.self) private var state
    let spaceID: Int64
    var body: some View {
        RemoteExploreContent(load: {
            try await state.api.all(id: \ReviewDTO.id) { Endpoints.spaceReviews(id: spaceID, page: $0, size: $1) }
        }) { reviews in
            List {
                let average = reviews.isEmpty ? 0 : Double(reviews.reduce(0) { $0 + $1.rating }) / Double(reviews.count)
                Text("평균 \(average, specifier: "%.1f")점 · 후기 \(reviews.count)개").font(.headline)
                ForEach(reviews, id: \.id) { review in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(review.reviewerName) · ★ \(review.rating)").font(.headline)
                        Text(review.content)
                        Text(ExploreDate.ago(review.createdAt)).font(.caption)
                        if let reply = review.reply {
                            Text("제공자 답글").font(.caption.bold())
                            Text(reply)
                        }
                    }
                }
            }
        }.navigationTitle("공간 후기")
    }
}

struct ExploreReport: View {
    @Environment(ExploreState.self) private var state
    @Environment(\.dismiss) private var dismiss
    let target: String
    let id: Int64
    @State private var reason = "FRAUD"
    @State private var detail = ""
    @State private var attachments: [PhotosPickerItem] = []
    @State private var sending = false
    @State private var error: String?
    private let reasons = [
        ("FRAUD", "사기"), ("FALSE_INFORMATION", "허위 정보"), ("ABUSIVE", "욕설·비방"), ("SPAM", "스팸"),
        ("INAPPROPRIATE", "부적절한 내용"), ("OTHER", "기타"),
    ]
    var body: some View {
        NavigationStack {
            Form {
                Picker("신고 사유", selection: $reason) { ForEach(reasons, id: \.0) { Text($0.1).tag($0.0) } }
                TextField("신고 내용", text: $detail.limited(1000), axis: .vertical)
                PhotosPicker(selection: $attachments, maxSelectionCount: 5, matching: .images) {
                    Text("사진 첨부 (\(attachments.count)/5)")
                }
                if let error { Text(error).foregroundStyle(.red) }
                Button(sending ? "보내는 중" : "신고하기") {
                    sending = true
                    Task {
                        defer { sending = false }
                        do {
                            var photos: [Data] = []
                            for item in attachments {
                                guard let data = try await item.loadTransferable(type: Data.self) else {
                                    throw ExploreFailure("사진을 불러오지 못했어요")
                                }
                                photos.append(data)
                            }
                            let request = ReportRequest(
                                targetType: target, targetId: id, reason: reason, detail: detail.trimmed)
                            _ = try await state.api.send(Endpoints.report(request: request, photos: photos))
                            dismiss()
                            state.show("신고를 접수했어요")
                        } catch { self.error = error.localizedDescription }
                    }
                }.disabled(detail.trimmed.isEmpty)
            }.disabled(sending).navigationTitle("신고").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("닫기") { dismiss() }.disabled(sending) }
        }.interactiveDismissDisabled(sending)
    }
}
