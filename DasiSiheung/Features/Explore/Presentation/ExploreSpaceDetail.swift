import SwiftUI

struct ExploreSpaceDetail: View {
    @Environment(ExploreState.self) private var state
    let id: Int64
    var body: some View {
        RemoteExploreContent(load: {
            do {
                let detail = try await state.api.send(Endpoints.space(id: id))
                guard detail.isOpen else {
                    throw ExploreNotFoundFailure(
                        title: "공간을 찾을 수 없어요",
                        message: "현재 신청을 받을 수 없는 공간이에요."
                    )
                }
                try Task.checkCancellation()
                state.setFavorite(detail.id, detail.favorited)
                return detail
            } catch let failure as APIError where [403, 404].contains(failure.status ?? 0) && failure.body?.code != nil {
                throw ExploreNotFoundFailure(
                    title: "공간을 찾을 수 없어요",
                    message: "삭제되었거나 비공개된 공간이에요."
                )
            }
        }, skeleton: {
            SpaceDetailSkeleton()
        }) { detail in SpaceDetailBody(space: detail) }
        .navigationTitle("공간 상세").navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

private enum DetailSheet: String, Identifiable {
    case dates, menu
    var id: Self { self }
}

private struct SpaceDetailBody: View {
    @Environment(ExploreState.self) private var state
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let space: SpaceDetailDTO
    @State private var sheet: DetailSheet?
    @State private var showPhotoViewer = false
    @State private var showEquipment = false
    @State private var photo = 0
    @State private var dates: RentalPeriod?
    var urls: [URL] { space.photos.sorted { $0.sortOrder < $1.sortOrder }.compactMap { ExploreFormat.media($0.url) } }
    private var latest: Date { ExploreDate.calendar.date(byAdding: .month, value: 6, to: ExploreDate.today)! }
    private var activityLabels: [String] {
        let mapped = space.activityTypes.compactMap { ExploreActivity(rawValue: $0)?.shortLabel }
        return mapped.isEmpty ? [ExploreRegion(server: space.region).label] : mapped
    }
    private var ruleLines: [String] {
        (space.rules ?? "")
            .split(whereSeparator: \.isNewline)
            .map { String($0).trimmed }
            .filter { !$0.isEmpty }
    }
    private var formattedRating: String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), space.ratingAverage)
    }
    private var displayDates: RentalPeriod {
        dates ?? state.dates
    }
    private var allDatesOpen: Bool {
        displayDates.valid(latest: latest, available: space.openDays)
    }
    private var equipmentCount: Int {
        space.equipment.count + space.facilities.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heroSection

                VStack(alignment: .leading, spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(activityLabels, id: \.self) { label in
                                ExplorePill(label, tone: .surface)
                            }
                        }
                    }

                    Text(space.title)
                        .dsTypography(DsType.titleL)
                        .foregroundStyle(DsColor.text)

                    NavigationLink {
                        SpaceReviews(spaceID: space.id, spaceTitle: space.title)
                    } label: {
                        HStack(spacing: 4) {
                            DsIcon(.starFill, size: 16, color: DsColor.star)
                            Text(formattedRating)
                                .dsTypography(DsType.labelBold)
                                .foregroundStyle(DsColor.text)
                            Text("후기 \(space.reviewCount)개")
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(DsColor.textSub)
                            DsIcon(.chevronRight, size: 14, color: DsColor.textSub)
                        }
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("별점 \(formattedRating), 후기 \(space.reviewCount)개")

                    HStack(spacing: 6) {
                        DsIcon(.pin, size: 15, color: DsColor.textSub)
                        Text(space.fullAddress)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("지도 보기") {
                            state.push(.mapFocus(space.id))
                        }
                        .dsTypography(DsType.captionBold)
                        .foregroundStyle(DsColor.text)
                        .frame(minHeight: 32)
                    }

                    HStack(spacing: 0) {
                        keyFact(label: "면적", value: space.areaSqm > 0 ? "\(space.areaSqm)㎡" : "-")
                        Rectangle().fill(DsColor.line).frame(width: 1, height: 28)
                        keyFact(
                            label: "수용 인원",
                            value: (space.maxCapacity ?? 0) > 0 ? "최대 \(space.maxCapacity!)명" : "정보 없음"
                        )
                        Rectangle().fill(DsColor.line).frame(width: 1, height: 28)
                        keyFact(label: "대관 단위", value: "1일")
                    }
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity)
                    .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                    .padding(.top, 4)
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 20)

                bandDivider
                reviewHistory

                bandDivider

                VStack(alignment: .leading, spacing: 14) {
                    Text("이용 날짜 · 요금")
                        .dsTypography(DsType.heading)
                        .foregroundStyle(DsColor.text)

                    let rangeTitle = "\(ExploreDate.format(displayDates.start, "M.d (E)")) – \(ExploreDate.format(displayDates.end, "M.d (E)"))"
                    Button {
                        sheet = .dates
                    } label: {
                        HStack(spacing: DsSpace.md) {
                            DsIcon(.calendar, size: 22, color: DsColor.text)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rangeTitle)
                                    .dsTypography(DsType.labelBold)
                                    .foregroundStyle(DsColor.text)
                                Text(
                                    allDatesOpen
                                        ? "\(displayDates.days)일 · 모두 예약 가능"
                                        : "\(displayDates.days)일 · 일부 날짜는 예약이 확정됐어요"
                                )
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(allDatesOpen ? DsColor.success : DsColor.warning)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Text("변경")
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(DsColor.textSub)
                            DsIcon(.chevronRight, size: 14, color: DsColor.textSub)
                        }
                        .padding(.horizontal, 17)
                        .padding(.vertical, 18)
                        .background(DsColor.surfaceRaised, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                        .overlay {
                            RoundedRectangle(cornerRadius: DsRadius.sm)
                                .strokeBorder(DsColor.line, lineWidth: 1)
                        }
                    }
                    .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))

                    VStack(spacing: 12) {
                        HStack {
                            Text("1일 요금")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                            Spacer()
                            Text(space.dailyPrice > 0 ? ExploreFormat.won(space.dailyPrice) : "가격 문의")
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(DsColor.text)
                        }

                        DsDivider()
                        HStack {
                            Text("\(displayDates.days)일 합계")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                            Spacer()
                            Text(
                                space.dailyPrice > 0
                                    ? ExploreFormat.won(space.dailyPrice * displayDates.days)
                                    : "가격 문의"
                            )
                            .dsTypography(DsType.headingL)
                            .foregroundStyle(DsColor.text)
                        }
                    }

                    if space.acceptsPrice {
                        HStack(spacing: DsSpace.sm) {
                            ExplorePill("금액 협의", tone: .point)
                            Text("신청서에서 희망 가격을 제안할 수 있어요")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(DsColor.pointTint, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                    }

                    Text("회색 날짜는 이미 예약이 확정된 날이에요. 같은 날짜 신청이 겹쳐도 접수되고, 제공자가 한 건을 승인하면 나머지는 자동 취소돼요.")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 24)

                if !space.description.trimmed.isEmpty {
                    bandDivider
                    VStack(alignment: .leading, spacing: 14) {
                        Text("공간 소개")
                            .dsTypography(DsType.heading)
                            .foregroundStyle(DsColor.text)
                        Text(space.description)
                            .dsTypography(DsType.body)
                            .foregroundStyle(DsColor.text)
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.vertical, 24)
                }

                bandDivider

                VStack(alignment: .leading, spacing: 4) {
                    ExploreSectionHead(
                        title: "시설 및 비품",
                        actionTitle: "전체 \(equipmentCount)개"
                    ) {
                        showEquipment = true
                    }

                    let previewRows: [(name: String, note: String)] =
                        space.equipment.map { ($0.name, "\($0.quantity)개") }
                        + space.facilities.map { (ExploreFormat.facilities[$0] ?? $0, "기본 제공") }
                    ForEach(Array(previewRows.enumerated()), id: \.offset) { index, row in
                        ExploreEquipmentRow(
                            name: row.name,
                            note: row.note,
                            status: .included,
                            divider: index != previewRows.count - 1
                        )
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 24)

                bandDivider

                VStack(alignment: .leading, spacing: 14) {
                    Text("공간 제공자")
                        .dsTypography(DsType.heading)
                        .foregroundStyle(DsColor.text)

                    let hostName = (space.provider?.name.trimmed.isEmpty == false)
                        ? space.provider!.name.trimmed
                        : "공간 제공자"
                    HStack(spacing: 12) {
                        DsAvatar(initial: String(hostName.prefix(1)), size: 48, gradient: false)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hostName)
                                .dsTypography(DsType.labelBold)
                                .foregroundStyle(DsColor.text)
                            Text("보통 1시간 이내 응답")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Button {
                            state.push(.chat(.space(space.id)))
                        } label: {
                            Text("채팅하기")
                                .dsTypography(DsType.captionBold)
                                .foregroundStyle(DsColor.text)
                                .padding(.horizontal, 15)
                                .frame(minHeight: 40)
                                .overlay {
                                    Capsule().strokeBorder(DsColor.line, lineWidth: 1)
                                }
                        }
                        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 24)

                if !ruleLines.isEmpty {
                    bandDivider
                    VStack(alignment: .leading, spacing: 14) {
                        Text("이용 수칙")
                            .dsTypography(DsType.heading)
                            .foregroundStyle(DsColor.text)
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(ruleLines, id: \.self) { line in
                                HStack(alignment: .top, spacing: 8) {
                                    Circle()
                                        .fill(DsColor.textSub)
                                        .frame(width: 4, height: 4)
                                        .padding(.top, 7)
                                    Text(line)
                                        .dsTypography(DsType.caption)
                                        .foregroundStyle(DsColor.text)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.vertical, 24)
                }

                Spacer().frame(height: 16)
            }
        }
        .background(DsColor.bg)
        .dsScrollEdgeEffect(.all)
        .navigationDestination(isPresented: $showEquipment) {
            SpaceEquipment(space: space)
        }
        .toolbar {
            let isFavorite = state.favorites.contains(space.id)
            Button {
                Task { await state.toggleFavorite(space.id) }
            } label: {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .foregroundStyle(isFavorite ? DsColor.point : DsColor.text)
            }
            .disabled(state.favoriteBusy.contains(space.id))
            .accessibilityLabel("찜 전환")

            if let url = ExploreFormat.shareURL(space.id) {
                ShareLink(item: url, message: Text(ExploreFormat.shareText(space))) {
                    Label("공유", systemImage: "square.and.arrow.up")
                        .foregroundStyle(DsColor.text)
                }
            }

            Button {
                sheet = .menu
            } label: {
                DsIcon(.more, size: 20, color: DsColor.text)
            }
            .accessibilityLabel("더보기")
        }
        .safeAreaInset(edge: .bottom) {
            DsBottomCta {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DsSpace.sm))
                    : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    VStack(alignment: .leading, spacing: 2) {
                        ExplorePriceText(dailyPrice: space.dailyPrice, large: true)
                        if space.acceptsPrice {
                            Text("금액 협의 가능")
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(DsColor.pointText)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 4)

                    DsButton("신청하기") {
                        state.push(.apply(space.id))
                    }
                    .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : 176)
                }
            }
        }
        .task(id: space.id) {
            if dates == nil, state.dates.valid(latest: latest, available: space.openDays) { dates = state.dates }
        }
        .sheet(item: $sheet) { current in
            switch current {
            case .dates:
                ExploreCalendar(period: displayDates, latest: latest, available: space.openDays) {
                    dates = $0
                }
            case .menu:
                DsBottomSheet {
                    VStack(spacing: 4) {
                        Button {
                            sheet = nil
                            state.push(.report(CommonReportTarget(
                                kind: CommonReportKinds.space,
                                id: String(space.id),
                                title: space.title
                            )))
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

                        Spacer().frame(height: 8)
                        DsButton("닫기", style: .secondary) {
                            sheet = nil
                        }
                    }
                }
                .tint(DsColor.text)
            }
        }
        .fullScreenCover(isPresented: $showPhotoViewer) {
            PhotoViewer(urls: urls, index: photo)
        }
    }

    private var reviewHistory: some View {
        VStack(alignment: .leading, spacing: 8) {
            ExploreSectionHead(title: "이전 이용 기록", actionTitle: "후기 전체보기") {
                state.push(.spaceReviews(space.id, title: space.title))
            }

            RemoteExploreContent(load: {
                let page = try await state.api.send(Endpoints.spaceReviews(id: space.id, size: 2))
                return Array(latestSpaceReviews(page.content).prefix(2))
            }, skeleton: {
                ProgressView().accessibilityLabel("이용 기록 불러오는 중")
            }) { reviews in
                if reviews.isEmpty {
                    Text("아직 공개된 이용 후기가 없어요.")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                } else {
                    ForEach(reviews, id: \.id) { review in
                        SpaceReviewRow(review: review, preview: true)
                    }
                }
            }
        }
        .padding(.horizontal, DsSpace.gutter)
        .padding(.vertical, 20)
    }

    @ViewBuilder
    private var heroSection: some View {
        if urls.isEmpty {
            DsImage(url: nil)
                .frame(maxWidth: .infinity)
                .frame(height: 280)
        } else {
            ZStack(alignment: .bottomTrailing) {
                TabView(selection: $photo) {
                    ForEach(urls.indices, id: \.self) { i in
                        Button {
                            showPhotoViewer = true
                        } label: {
                            DsImage(
                                url: urls[i],
                                contentDescription: "\(space.title) 사진 \(i + 1)/\(urls.count)"
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(.plain)
                        .tag(i)
                        .accessibilityLabel("공간 사진 \(i + 1) 확대")
                    }
                }
                .frame(height: 280)
                .tabViewStyle(.page(indexDisplayMode: .never))

                if urls.count > 1 {
                    ExplorePill("\(photo + 1) / \(urls.count)", tone: .shade)
                        .padding(14)
                }
            }
        }
    }

    private var bandDivider: some View {
        Rectangle()
            .fill(DsColor.surface)
            .frame(maxWidth: .infinity)
            .frame(height: 8)
            .accessibilityHidden(true)
    }

    private func keyFact(label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Text(value)
                .dsTypography(DsType.labelBold)
                .foregroundStyle(DsColor.text)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct SpaceEquipment: View {
    let space: SpaceDetailDTO

    var body: some View {
        DsSubScreen(title: "시설 및 비품") {
            Spacer().frame(height: 8)
            Text(space.title)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)

            Spacer().frame(height: 16)
            Text("빌려주는 비품 \(space.equipment.count)개")
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
            Spacer().frame(height: 4)
            if space.equipment.isEmpty {
                Text("제공자가 등록한 비품이 없어요.")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                    .padding(.vertical, 12)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(space.equipment.enumerated()), id: \.offset) { index, item in
                        ExploreEquipmentRow(
                            name: item.name,
                            note: "\(item.quantity)개",
                            status: .included,
                            divider: index < space.equipment.count - 1
                        )
                    }
                }
            }

            Spacer().frame(height: 20)
            Text("보유 시설 \(space.facilities.count)개")
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
            Spacer().frame(height: 4)
            if space.facilities.isEmpty {
                Text("등록된 시설 정보가 없어요.")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                    .padding(.vertical, 12)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(space.facilities.enumerated()), id: \.offset) { index, code in
                        ExploreEquipmentRow(
                            name: ExploreFormat.facilities[code] ?? code,
                            note: "기본 제공",
                            status: .included,
                            divider: index < space.facilities.count - 1
                        )
                    }
                }
            }

            Spacer().frame(height: 24)
        }
    }
}

private enum SpaceReviewSort: String, CaseIterable {
    case latest = "최신순"
    case high = "평점 높은순"
    case low = "평점 낮은순"
}

struct SpaceReviews: View {
    @Environment(ExploreState.self) private var state
    let spaceID: Int64
    var spaceTitle: String? = nil
    @State private var sort: SpaceReviewSort = .latest
    @State private var activity: ExploreActivity?
    @State private var keyword = ""

    var body: some View {
        RemoteExploreContent(load: {
            try await state.api.all(id: \ReviewDTO.id) { Endpoints.spaceReviews(id: spaceID, page: $0, size: $1) }
        }) { reviews in
            let activities = Set(reviews.compactMap(\.reviewActivity))
            let visible = sortedReviews(reviews.filter { $0.matches(activity: activity, keyword: keyword) })
            DsSubScreen(title: "이용 후기") {
                if let resolvedTitle = (spaceTitle?.trimmed.isEmpty == false ? spaceTitle : reviews.first?.spaceTitle),
                   !resolvedTitle.trimmed.isEmpty {
                    Spacer().frame(height: 8)
                    Text(resolvedTitle)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }

                Spacer().frame(height: 16)
                reviewSummaryCard(reviews)
                Spacer().frame(height: 16)

                if !reviews.isEmpty {
                    DsInputField(text: $keyword, label: "후기 검색", placeholder: "예: 커피")
                    Spacer().frame(height: 12)
                }

                if !activities.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            DsChip("전체 활동", selected: activity == nil) { activity = nil }
                            ForEach(ExploreActivity.allCases.filter { activities.contains($0) }, id: \.self) { option in
                                DsChip(option.label, selected: activity == option) { activity = option }
                            }
                        }
                    }
                    Spacer().frame(height: 8)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SpaceReviewSort.allCases, id: \.self) { option in
                            DsChip(option.rawValue, selected: sort == option) {
                                sort = option
                            }
                        }
                    }
                }

                if visible.isEmpty {
                    Text(reviews.isEmpty ? "아직 후기가 없어요." : "조건에 맞는 후기가 없어요.")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                        .padding(.vertical, 24)
                } else {
                    VStack(spacing: 0) {
                        ForEach(visible, id: \.id) { review in
                            SpaceReviewRow(review: review)
                        }
                    }
                }

                Spacer().frame(height: 24)
            }
        }
        .navigationTitle("이용 후기")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private func sortedReviews(_ reviews: [ReviewDTO]) -> [ReviewDTO] {
        switch sort {
        case .latest:
            return latestSpaceReviews(reviews)
        case .high:
            return reviews.sorted { $0.rating != $1.rating ? $0.rating > $1.rating : $0.id > $1.id }
        case .low:
            return reviews.sorted { $0.rating != $1.rating ? $0.rating < $1.rating : $0.id > $1.id }
        }
    }

    private func reviewSummaryCard(_ reviews: [ReviewDTO]) -> some View {
        let average = reviews.isEmpty ? 0.0 : Double(reviews.reduce(0) { $0 + $1.rating }) / Double(reviews.count)
        let avgText = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), average)
        let total = max(1, reviews.count)

        return HStack(spacing: 12) {
            VStack(spacing: 4) {
                Text(avgText)
                    .dsTypography(DsType.display)
                    .foregroundStyle(DsColor.text)
                HStack(spacing: 2) {
                    ForEach(1...5, id: \.self) { idx in
                        let filled = !reviews.isEmpty && Double(idx) <= average.rounded()
                        DsIcon(filled ? .starFill : .star, size: 13, color: filled ? DsColor.star : DsColor.lineStrong)
                    }
                }
                Text("후기 \(reviews.count)개")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
            .frame(width: 96)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("평균 별점 \(avgText), 후기 \(reviews.count)개")

            VStack(spacing: 4) {
                ForEach((1...5).reversed(), id: \.self) { score in
                    let count = reviews.filter { $0.rating == score }.count
                    HStack(spacing: 8) {
                        Text("\(score)점")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                            .frame(width: 24, alignment: .leading)
                        Capsule()
                            .fill(DsColor.line)
                            .frame(maxWidth: .infinity)
                            .frame(height: 6)
                            .overlay(alignment: .leading) {
                                GeometryReader { proxy in
                                    if count > 0 {
                                        Capsule()
                                            .fill(DsColor.star)
                                            .frame(width: proxy.size.width * CGFloat(count) / CGFloat(total), height: 6)
                                    }
                                }
                            }
                        Text("\(count)")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                            .frame(width: 20, alignment: .trailing)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))
    }

}

private func latestSpaceReviews(_ reviews: [ReviewDTO]) -> [ReviewDTO] {
    reviews.sorted {
        let firstDate = $0.createdAt ?? ""
        let secondDate = $1.createdAt ?? ""
        return firstDate == secondDate ? $0.id > $1.id : firstDate > secondDate
    }
}

private struct SpaceReviewRow: View {
    let review: ReviewDTO
    var preview = false

    var body: some View {
        let trimmedName = review.reviewerName.trimmed
        let initial = trimmedName.isEmpty ? "익" : String(trimmedName.prefix(1))
        let dateLabel = CommonFormatters.dotDate(review.createdAt)
        let period = review.usagePeriodLabel
        let meta = [review.reviewActivity?.label, period.map { "이용 \($0)" }, !preview || period == nil ? dateLabel : nil]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                DsAvatar(initial: initial, size: 36, gradient: false)
                VStack(alignment: .leading, spacing: 2) {
                    Text(trimmedName.isEmpty ? "이용자" : trimmedName)
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                    if !meta.isEmpty {
                        Text(meta)
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 3) {
                    DsIcon(.starFill, size: 14, color: DsColor.star)
                    Text("\(review.rating)")
                        .dsTypography(DsType.captionBold)
                        .foregroundStyle(DsColor.text)
                }
            }

            Text(review.content)
                .dsTypography(DsType.body)
                .foregroundStyle(DsColor.text)
                .lineLimit(preview ? 3 : nil)

            if !preview, let reply = review.reply, !reply.trimmed.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("제공자 답글")
                            .dsTypography(DsType.captionBold)
                            .foregroundStyle(DsColor.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let repliedAt = review.repliedAt, !ExploreDate.ago(repliedAt).isEmpty {
                            Text(ExploreDate.ago(repliedAt))
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                        }
                    }
                    Text(reply)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
            }

            DsDivider()
                .padding(.top, 6)
        }
        .padding(.top, 16)
    }
}
