import SwiftUI

struct ExploreNotFoundFailure: LocalizedError {
    let title: String
    let message: String
    var errorDescription: String? { message }
}

enum ExploreThemeLabel {
    static func label(for code: String?) -> String? {
        switch code {
        case "FOOD_ALLEY": return "먹자골목"
        case "CHICKEN_ALLEY": return "치킨골목"
        case "CAFE_STREET": return "카페거리"
        case "CAMPUS_TOWN": return "대학가"
        case "WATERFRONT": return "수변 관광지"
        case "RESIDENTIAL": return "주거 밀집 상권"
        case "INDUSTRIAL": return "산업단지 배후 상권"
        default: return nil
        }
    }
}

struct RemoteExploreContent<Value, Skeleton: View, Content: View>: View {
    let load: () async throws -> Value
    @ViewBuilder let skeleton: () -> Skeleton
    @ViewBuilder let content: (Value) -> Content
    @Environment(\.dismiss) private var dismiss
    @State private var value: Value?
    @State private var error: String?
    @State private var notFound: ExploreNotFoundFailure?
    @State private var attempt = 0

    init(
        load: @escaping () async throws -> Value,
        @ViewBuilder skeleton: @escaping () -> Skeleton,
        @ViewBuilder content: @escaping (Value) -> Content
    ) {
        self.load = load
        self.skeleton = skeleton
        self.content = content
    }

    var body: some View {
        Group {
            if let value {
                content(value)
            } else if let notFound {
                DsNotFoundScreen(
                    topTitle: "",
                    onBack: { dismiss() },
                    title: notFound.title,
                    message: notFound.message
                )
            } else if let error {
                DsErrorState(message: error, onRetry: { attempt += 1 })
                    .padding(.horizontal, DsSpace.gutter)
            } else if Skeleton.self != EmptyView.self {
                skeleton()
            } else {
                VStack {
                    Spacer(minLength: 24)
                    DsSpinner(size: 28, color: DsColor.point)
                        .accessibilityLabel("불러오는 중")
                    Spacer(minLength: 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .task(id: attempt) {
            guard value == nil else { return }
            error = nil
            notFound = nil
            do {
                let result = try await load()
                try Task.checkCancellation()
                value = result
            } catch let failure as ExploreNotFoundFailure {
                if !Task.isCancelled { self.notFound = failure }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}

extension RemoteExploreContent where Skeleton == EmptyView {
    init(
        load: @escaping () async throws -> Value,
        @ViewBuilder content: @escaping (Value) -> Content
    ) {
        self.init(load: load, skeleton: { EmptyView() }, content: content)
    }
}

struct ExplorePeopleStepper: View {
    @Binding var value: Int
    let max: Int

    private var upperBound: Int {
        Swift.max(1, max)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.sm)
        HStack(spacing: 0) {
            DsIconButton(
                .minus,
                accessibilityLabel: "인원 줄이기",
                tint: value > 1 ? DsColor.text : DsColor.inactive
            ) {
                if value > 1 {
                    value = min(upperBound, value - 1)
                }
            }
            .disabled(value <= 1)

            Text("\(value)명")
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("인원 \(value)명")

            DsIconButton(
                .plus,
                accessibilityLabel: "인원 늘리기",
                tint: value < upperBound ? DsColor.text : DsColor.inactive
            ) {
                if value < upperBound {
                    value = Swift.max(1, value + 1)
                }
            }
            .disabled(value >= upperBound)
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(DsColor.bg, in: shape)
        .overlay {
            shape.strokeBorder(DsColor.lineStrong, lineWidth: 1)
        }
    }
}

struct ExploreStepProgress: View {
    let label: String
    let step: Int
    let total: Int

    init(label: String, step: Int, total: Int = 3) {
        self.label = label
        self.step = step
        self.total = total
    }

    private var ratio: CGFloat {
        let safeTotal = max(1, total)
        let clampedStep = min(max(0, step), safeTotal)
        return CGFloat(clampedStep) / CGFloat(safeTotal)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(label)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(step)/\(total)")
                    .dsTypography(DsType.captionBold)
                    .foregroundStyle(DsColor.pointText)
            }

            Capsule()
                .fill(DsColor.surface)
                .frame(maxWidth: .infinity)
                .frame(height: 4)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(DsColor.point)
                            .frame(width: proxy.size.width * ratio, height: 4)
                    }
                }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(total)단계 중 \(step)단계, \(label)")
    }
}

enum ExploreStatusBadgeTone: Sendable {
    case point
    case danger
    case neutral
}

struct ExploreStatusBadge: View {
    let text: String
    let tone: ExploreStatusBadgeTone

    init(_ text: String, tone: ExploreStatusBadgeTone) {
        self.text = text
        self.tone = tone
    }

    private var colors: (background: Color, foreground: Color) {
        switch tone {
        case .point: return (DsColor.pointTint, DsColor.pointText)
        case .danger: return (DsColor.surface, DsColor.danger)
        case .neutral: return (DsColor.surface, DsColor.text)
        }
    }

    var body: some View {
        let spec = colors
        Text(text)
            .dsTypography(DsType.captionBold)
            .foregroundStyle(spec.foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(spec.background, in: Capsule())
    }
}

struct ExploreCalendar: View {
    @Environment(\.dismiss) private var dismiss
    let today: Date
    let latest: Date
    let available: Set<Date>?
    let onClear: (() -> Void)?
    let select: (RentalPeriod) -> Void
    private let hasInitialSelection: Bool
    @State private var month: Date
    @State private var start: Date?
    @State private var end: Date?
    @State private var message: String?
    private let calendar = ExploreDate.calendar

    init(
        period: RentalPeriod?, latest: Date, available: Set<Date>? = nil, today: Date = ExploreDate.today,
        onClear: (() -> Void)? = nil,
        select: @escaping (RentalPeriod) -> Void
    ) {
        self.latest = latest
        self.available = available
        self.today = today
        self.onClear = onClear
        self.select = select
        let valid = period.flatMap { $0.valid(today: today, latest: latest, available: available) ? $0 : nil }
        self.hasInitialSelection = valid != nil
        _start = State(initialValue: valid?.start)
        _end = State(initialValue: valid?.end)
        let day = valid?.start ?? available?.filter { $0 >= today && $0 <= latest }.min() ?? today
        _month = State(initialValue: ExploreDate.calendar.dateInterval(of: .month, for: day)!.start)
    }

    private var selection: RentalPeriod? { start.map { RentalPeriod(start: $0, end: end ?? $0) } }
    private func move(_ delta: Int) { month = calendar.date(byAdding: .month, value: delta, to: month)! }

    private func tap(_ day: Date) {
        message = nil
        guard let start, end == nil, day >= start else {
            self.start = day
            end = nil
            return
        }
        let range = RentalPeriod(start: start, end: day)
        guard range.valid(today: today, latest: latest, available: available) else {
            message = range.days > 30 ? "최대 30일까지 선택할 수 있어요" : "예약할 수 없는 날짜가 포함돼 있어요"
            return
        }
        end = day
    }

    var body: some View {
        let canMovePrev = month > calendar.dateInterval(of: .month, for: today)!.start
        let canMoveNext = !calendar.isDate(month, equalTo: latest, toGranularity: .month)
        NavigationStack {
            VStack(spacing: 16) {
                HStack(spacing: 8) {
                    DsIconButton(
                        .back,
                        accessibilityLabel: "이전 달",
                        tint: canMovePrev ? DsColor.text : DsColor.inactive,
                        iconSize: 18
                    ) {
                        move(-1)
                    }
                    .disabled(!canMovePrev)

                    Text(ExploreDate.format(month, "yyyy년 M월"))
                        .dsTypography(DsType.heading)
                        .foregroundStyle(DsColor.text)
                        .frame(maxWidth: .infinity)

                    DsIconButton(
                        .chevronRight,
                        accessibilityLabel: "다음 달",
                        tint: canMoveNext ? DsColor.text : DsColor.inactive,
                        iconSize: 18
                    ) {
                        move(1)
                    }
                    .disabled(!canMoveNext)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 6) {
                    ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) { weekday in
                        Text(weekday)
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.textSub)
                            .frame(height: 24)
                    }

                    ForEach(0..<(calendar.component(.weekday, from: month) - 1), id: \.self) { _ in
                        Color.clear.frame(height: 44)
                    }

                    ForEach(0..<(calendar.range(of: .day, in: .month, for: month)?.count ?? 0), id: \.self) { offset in
                        let day = ExploreDate.adding(offset, to: month)
                        let disabled = day < today || day > latest || available?.contains(day) == false
                        let selected = selection.map { day >= $0.start && day <= $0.end } ?? false
                        let isEndpoint = selection.map { day == $0.start || day == $0.end } ?? false
                        let isToday = calendar.isDate(day, inSameDayAs: today)

                        Button {
                            tap(day)
                        } label: {
                            ZStack {
                                if selected && !isEndpoint {
                                    Rectangle()
                                        .fill(DsColor.pointTint)
                                }
                                if isEndpoint {
                                    Circle()
                                        .fill(DsColor.point)
                                        .frame(width: 40, height: 40)
                                } else if isToday && !disabled {
                                    Circle()
                                        .strokeBorder(DsColor.point, lineWidth: 1)
                                        .frame(width: 40, height: 40)
                                }
                                Text("\(offset + 1)")
                                    .dsTypography(isEndpoint ? DsType.labelBold : DsType.label)
                                    .foregroundStyle(
                                        isEndpoint
                                            ? DsColor.onPoint
                                            : (disabled ? DsColor.inactive : DsColor.text)
                                    )
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(disabled)
                        .accessibilityLabel(ExploreDate.format(day, "M월 d일 EEEE"))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }

                Text(message ?? selection?.short ?? "시작일과 종료일을 선택해 주세요")
                    .dsTypography(DsType.label)
                    .foregroundStyle(message != nil ? DsColor.danger : DsColor.textSub)
                    .frame(maxWidth: .infinity, alignment: .leading)

                DsPrimaryButton("선택 완료", enabled: selection != nil && message == nil) {
                    if let selection {
                        select(selection)
                        dismiss()
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(DsSpace.gutter)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(DsColor.bg.ignoresSafeArea())
            .navigationTitle("이용 기간")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                }
                if let onClear, hasInitialSelection || selection != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("초기화") {
                            onClear()
                            dismiss()
                        }
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.textSub)
                    }
                }
            }
        }
        .tint(DsColor.text)
        .presentationDetents([.height(520), .large])
    }
}

struct PeopleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var people: Int
    let maxPeople: Int
    let onClear: (() -> Void)?
    let select: (Int) -> Void

    init(_ count: Int, maxPeople: Int, onClear: (() -> Void)? = nil, select: @escaping (Int) -> Void) {
        let safeMax = max(1, maxPeople)
        self.maxPeople = safeMax
        self.onClear = onClear
        self.select = select
        _people = State(initialValue: min(max(1, count), safeMax))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                Text("이용 인원")
                    .dsTypography(DsType.titleL)
                    .foregroundStyle(DsColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let onClear {
                    Button("선택 해제") {
                        onClear()
                        dismiss()
                    }
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.textSub)
                    .frame(minHeight: 36)
                }
            }

            Spacer().frame(height: 16)

            ExplorePeopleStepper(value: $people, max: maxPeople)

            Spacer().frame(height: 8)

            Text("최대 \(maxPeople)명까지 고를 수 있어요")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)

            Spacer().frame(height: 16)

            DsPrimaryButton("확인") {
                select(people)
                dismiss()
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DsColor.bg.ignoresSafeArea())
        .tint(DsColor.text)
        .presentationDetents([.height(250)])
        .presentationDragIndicator(.visible)
    }
}

struct ExplorePhoto: View {
    let url: URL?
    var body: some View {
        DsImage(url: url)
    }
}

struct PhotoViewer: View {
    let urls: [URL]
    @State var index: Int
    @Environment(\.dismiss) private var dismiss
    @State private var zoomed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(urls.indices, id: \.self) { i in
                    ZoomPhoto(url: urls[i], isZoomed: $zoomed)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .scrollDisabled(zoomed)
            .onChange(of: index) { _, _ in
                zoomed = false
            }

            VStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        DsIcon(.close, size: 22, color: .white)
                            .frame(width: 44, height: 44)
                            .background(Color.black.opacity(0.5), in: Circle())
                    }
                    .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                    .accessibilityLabel("사진 닫기")

                    Spacer()

                    if urls.count > 1 {
                        Text("\(index + 1) / \(urls.count)")
                            .dsTypography(DsType.captionBold)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.black.opacity(0.5), in: Capsule())
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                Spacer()

                Text(urls.count > 1 ? "옆으로 넘겨 다른 사진을 볼 수 있어요" : "두 번 탭하거나 두 손가락으로 벌려 확대해요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(Color.white.opacity(0.7))
                    .padding(.bottom, 16)
            }
        }
    }
}

private struct ZoomPhoto: View {
    let url: URL
    @Binding var isZoomed: Bool
    @State private var scale = 1.0
    @GestureState private var magnify = 1.0
    @State private var offset = CGSize.zero
    @GestureState private var drag = CGSize.zero

    var body: some View {
        GeometryReader { geo in
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                case .failure:
                    Text("사진을 불러오지 못했어요")
                        .dsTypography(DsType.body)
                        .foregroundStyle(Color.white.opacity(0.8))
                default:
                    DsSpinner(size: 28, color: .white)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .scaleEffect(min(4, max(1, scale * magnify)))
            .offset(x: offset.width + drag.width, y: offset.height + drag.height)
            .gesture(
                MagnifyGesture().updating($magnify) { value, state, _ in state = value.magnification }
                    .onEnded { value in
                        scale = min(4, max(1, scale * value.magnification))
                        if scale <= 1 { offset = .zero }
                        isZoomed = scale > 1
                    }
            )
            .simultaneousGesture(
                DragGesture().updating($drag) { value, state, _ in
                    if scale > 1 { state = value.translation }
                }.onEnded { value in
                    let x = (scale - 1) * geo.size.width / 2
                    let y = (scale - 1) * geo.size.height / 2
                    offset = CGSize(
                        width: min(x, max(-x, offset.width + value.translation.width)),
                        height: min(y, max(-y, offset.height + value.translation.height)))
                }
            )
            .onTapGesture(count: 2) {
                scale = scale > 1 ? 1 : 2.5
                offset = .zero
                isZoomed = scale > 1
            }
        }.clipped()
    }
}

extension Binding where Value == String {
    func limited(_ length: Int, digits: Bool = false) -> Self {
        Binding(
            get: { wrappedValue },
            set: { text in
                wrappedValue = (digits ? text.filter { ("0"..."9").contains(String($0)) } : text).limitedUTF16(length)
            })
    }
}

struct SpaceRow: View {
    let space: SpaceSummaryDTO
    var body: some View {
        HStack(spacing: 12) {
            DsImage(url: ExploreFormat.media(space.thumbnailUrl), cornerRadius: DsRadius.sm)
                .frame(width: 86, height: 80)
            VStack(alignment: .leading, spacing: 4) {
                Text(ExploreRegion(server: space.region).label)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                Text(space.title)
                    .dsTypography(DsType.heading)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                ExplorePriceText(dailyPrice: space.dailyPrice)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

enum ExplorePillTone: Sendable {
    case raised
    case shade
    case point
    case surface
}

struct ExplorePill: View {
    let text: String
    let tone: ExplorePillTone

    init(text: String, tone: ExplorePillTone) {
        self.text = text
        self.tone = tone
    }

    init(_ text: String, tone: ExplorePillTone) {
        self.text = text
        self.tone = tone
    }

    private var colors: (background: Color, foreground: Color, style: DsTextStyle) {
        switch tone {
        case .raised: (DsColor.surfaceRaised, DsColor.text, DsType.captionBold)
        case .shade: (DsColor.shade, DsColor.onMedia, DsType.captionStrong)
        case .point: (DsColor.point, DsColor.onPoint, DsType.captionBold)
        case .surface: (DsColor.surface, DsColor.textSub, DsType.captionStrong)
        }
    }

    var body: some View {
        let spec = colors
        Text(text)
            .dsTypography(spec.style)
            .foregroundStyle(spec.foreground)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(spec.background, in: Capsule())
    }
}

struct ExploreFavButton: View {
    let isFavorite: Bool
    let disabled: Bool
    let onPhoto: Bool
    let iconSize: CGFloat
    let action: () -> Void

    init(
        isFavorite: Bool,
        disabled: Bool = false,
        onPhoto: Bool = true,
        iconSize: CGFloat = 24,
        action: @escaping () -> Void
    ) {
        self.isFavorite = isFavorite
        self.disabled = disabled
        self.onPhoto = onPhoto
        self.iconSize = iconSize
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Group {
                if isFavorite {
                    DsIcon(.heartFill, size: iconSize, color: DsColor.point)
                } else if onPhoto {
                    DsIcon(.heart, size: iconSize, color: DsColor.onMedia)
                        .shadow(color: DsColor.shade, radius: 2, y: 1)
                } else {
                    DsIcon(.heart, size: iconSize, color: DsColor.text)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
        .disabled(disabled)
        .accessibilityLabel("찜")
        .accessibilityValue(isFavorite ? "찜함" : "찜 안 함")
    }
}

struct ExploreRatingRow: View {
    let rating: Double
    let count: Int
    let starSize: CGFloat

    init(rating: Double, count: Int, starSize: CGFloat = 12) {
        self.rating = rating
        self.count = count
        self.starSize = starSize
    }

    private var formattedRating: String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), rating)
    }

    var body: some View {
        HStack(spacing: 3) {
            DsIcon(.starFill, size: starSize, color: DsColor.star)
            Text(formattedRating)
                .dsTypography(DsType.captionBold)
                .foregroundStyle(DsColor.text)
            Text("(\(count))")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("별점 \(formattedRating), 후기 \(count)개")
    }
}

struct ExplorePriceText: View {
    let dailyPrice: Int
    let large: Bool

    init(dailyPrice: Int, large: Bool = false) {
        self.dailyPrice = dailyPrice
        self.large = large
    }

    var body: some View {
        if dailyPrice <= 0 {
            Text("가격 문의")
                .dsTypography(large ? DsType.price : DsType.labelBold)
                .foregroundStyle(DsColor.textSub)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(ExploreFormat.won(dailyPrice))
                    .dsTypography(large ? DsType.price : DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                Text("/일")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

struct ExploreSearchPill: View {
    let placeholder: String
    let action: () -> Void

    init(placeholder: String, action: @escaping () -> Void) {
        self.placeholder = placeholder
        self.action = action
    }

    init(_ placeholder: String, action: @escaping () -> Void) {
        self.placeholder = placeholder
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                DsIcon(.search, size: 20, color: DsColor.text)
                Text(placeholder)
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.textSub)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))
        .accessibilityLabel(placeholder)
    }
}

struct ExploreDatePeopleBar: View {
    let period: RentalPeriod?
    let people: Int?
    let onTapDate: () -> Void
    let onClearDate: () -> Void
    let onTapPeople: () -> Void
    let onClearPeople: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DsRadius.sm)
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    dateSegment
                    DsDivider()
                    peopleSegment
                }
            } else {
                HStack(spacing: 0) {
                    dateSegment
                    Rectangle()
                        .fill(DsColor.line)
                        .frame(width: 1, height: 20)
                    peopleSegment
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .background(DsColor.bg, in: shape)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(DsColor.line, lineWidth: 1)
        }
    }

    private var dateSegment: some View {
        HStack(spacing: 0) {
            Button(action: onTapDate) {
                HStack(spacing: DsSpace.sm) {
                    DsIcon(.calendar, size: 16, color: period != nil ? DsColor.point : DsColor.textSub)
                    Text(period?.homeLabel ?? "날짜 선택")
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(period != nil ? DsColor.text : DsColor.textSub)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, 12)
                .padding(.trailing, period == nil ? 12 : 4)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
            .accessibilityLabel(period.map { "이용 날짜 \($0.homeLabel)" } ?? "이용 날짜 선택")

            if period != nil {
                Button(action: onClearDate) {
                    DsIcon(.close, size: 14, color: DsColor.textSub)
                        .frame(width: 32, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("이용 날짜 초기화")
            }
        }
    }

    private var peopleSegment: some View {
        HStack(spacing: 0) {
            Button(action: onTapPeople) {
                HStack(spacing: DsSpace.sm) {
                    DsIcon(.person, size: 16, color: people != nil ? DsColor.point : DsColor.textSub)
                    Text(people.map { "\($0)명" } ?? "인원 선택")
                        .dsTypography(DsType.captionStrong)
                        .foregroundStyle(people != nil ? DsColor.text : DsColor.textSub)
                        .lineLimit(1)
                }
                .padding(.leading, 12)
                .padding(.trailing, people == nil ? 12 : 4)
                .frame(minHeight: 48)
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 0))
            .accessibilityLabel(people.map { "이용 인원 \($0)명" } ?? "이용 인원 선택")

            if people != nil {
                Button(action: onClearPeople) {
                    DsIcon(.close, size: 14, color: DsColor.textSub)
                        .frame(width: 32, height: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("이용 인원 초기화")
            }
        }
    }
}

struct ExploreFilterButton: View {
    let count: Int
    let label: String
    let action: () -> Void

    init(count: Int, label: String = "필터", action: @escaping () -> Void) {
        self.count = count
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(DsColor.text)
                    .accessibilityHidden(true)
                Text(count > 0 ? "\(label) \(count)" : label)
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.text)
                    .lineLimit(1)
            }
            .padding(.leading, 14)
            .padding(.trailing, 16)
            .frame(height: 40)
            .background(DsColor.bg, in: Capsule())
            .overlay {
                Capsule().strokeBorder(DsColor.text, lineWidth: 1.5)
            }
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
    }
}

struct ExploreSectionHead: View {
    let title: String
    let actionTitle: String?
    let actionIcon: String
    let onAction: (() -> Void)?

    init(
        title: String,
        actionTitle: String? = nil,
        actionIcon: String = "chevron.right",
        onAction: (() -> Void)? = nil
    ) {
        self.title = title
        self.actionTitle = actionTitle
        self.actionIcon = actionIcon
        self.onAction = onAction
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .dsTypography(DsType.heading)
                .foregroundStyle(DsColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let actionTitle, let onAction {
                Button(action: onAction) {
                    HStack(spacing: 2) {
                        Text(actionTitle)
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.textSub)
                        Image(systemName: actionIcon)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(DsColor.textSub)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.field))
            }
        }
    }
}

struct SpaceCardSmall: View {
    let space: SpaceSummaryDTO
    let isFavorite: Bool
    let favoriteDisabled: Bool
    let onFavorite: () -> Void
    let onTap: () -> Void

    init(
        space: SpaceSummaryDTO,
        isFavorite: Bool,
        favoriteDisabled: Bool = false,
        onFavorite: @escaping () -> Void,
        onTap: @escaping () -> Void
    ) {
        self.space = space
        self.isFavorite = isFavorite
        self.favoriteDisabled = favoriteDisabled
        self.onFavorite = onFavorite
        self.onTap = onTap
    }

    private var metaCaption: String {
        let regionLabel = ExploreRegion(server: space.region).label
        let activityLabel = space.activityTypes.first
            .flatMap(ExploreActivity.init(rawValue:))?
            .shortLabel
        return [regionLabel, activityLabel].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 8) {
                    ZStack(alignment: .topLeading) {
                        DsImage(url: ExploreFormat.media(space.thumbnailUrl), cornerRadius: DsRadius.sm)
                            .frame(width: 156, height: 156)
                        if let theme = ExploreThemeLabel.label(for: space.commercialTheme) {
                            ExplorePill(theme, tone: .raised)
                                .padding(8)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(metaCaption)
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.textSub)
                            .lineLimit(1)
                        Text(space.title)
                            .dsTypography(DsType.captionStrong)
                            .foregroundStyle(DsColor.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        ExploreRatingRow(rating: space.ratingAverage, count: space.reviewCount)
                        ExplorePriceText(dailyPrice: space.dailyPrice)
                            .padding(.top, 4)
                    }
                }
                .frame(width: 156, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.sm))

            ExploreFavButton(
                isFavorite: isFavorite,
                disabled: favoriteDisabled,
                onPhoto: true,
                action: onFavorite
            )
            .padding(.top, 2)
            .padding(.trailing, 2)
        }
    }
}

struct SpaceCardLarge: View {
    let space: SpaceSummaryDTO
    let isFavorite: Bool
    let favoriteDisabled: Bool
    let onFavorite: () -> Void
    let onTap: () -> Void

    init(
        space: SpaceSummaryDTO,
        isFavorite: Bool,
        favoriteDisabled: Bool = false,
        onFavorite: @escaping () -> Void,
        onTap: @escaping () -> Void
    ) {
        self.space = space
        self.isFavorite = isFavorite
        self.favoriteDisabled = favoriteDisabled
        self.onFavorite = onFavorite
        self.onTap = onTap
    }

    private var metaCaption: String {
        let regionLabel = ExploreRegion(server: space.region).label
        let activityLabel = space.activityTypes.first
            .flatMap(ExploreActivity.init(rawValue:))?
            .shortLabel
        return [activityLabel, regionLabel].compactMap { $0 }.joined(separator: " · ")
    }

    private var specCaption: String {
        var parts: [String] = []
        if space.areaSqm > 0 {
            parts.append("\(space.areaSqm)㎡")
        }
        if let cap = space.maxCapacity, cap > 0 {
            parts.append("최대 \(cap)명")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 12) {
                    ZStack(alignment: .topLeading) {
                        DsImage(url: ExploreFormat.media(space.thumbnailUrl), cornerRadius: 16)
                            .frame(maxWidth: .infinity)
                            .frame(height: 200)
                        if let theme = ExploreThemeLabel.label(for: space.commercialTheme) {
                            ExplorePill(theme, tone: .raised)
                                .padding(12)
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(metaCaption)
                                .dsTypography(DsType.captionStrong)
                                .foregroundStyle(DsColor.textSub)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            ExploreRatingRow(rating: space.ratingAverage, count: space.reviewCount)
                        }
                        Text(space.title)
                            .dsTypography(DsType.subhead)
                            .foregroundStyle(DsColor.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !specCaption.isEmpty {
                            Text(specCaption)
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                .lineLimit(1)
                        }
                        ExplorePriceText(dailyPrice: space.dailyPrice, large: true)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 16))

            ExploreFavButton(
                isFavorite: isFavorite,
                disabled: favoriteDisabled,
                onPhoto: true,
                iconSize: 28,
                action: onFavorite
            )
            .padding(.top, 2)
            .padding(.trailing, 2)
        }
    }
}

struct SpaceListCard: View {
    let space: SpaceSummaryDTO
    let isFavorite: Bool
    let favoriteDisabled: Bool
    let onFavorite: () -> Void
    let onTap: () -> Void

    init(
        space: SpaceSummaryDTO,
        isFavorite: Bool,
        favoriteDisabled: Bool = false,
        onFavorite: @escaping () -> Void,
        onTap: @escaping () -> Void
    ) {
        self.space = space
        self.isFavorite = isFavorite
        self.favoriteDisabled = favoriteDisabled
        self.onFavorite = onFavorite
        self.onTap = onTap
    }

    private var specLine: String {
        var parts = [ExploreRegion(server: space.region).label]
        if space.areaSqm > 0 { parts.append("\(space.areaSqm)㎡") }
        if let cap = space.maxCapacity, cap > 0 { parts.append("최대 \(cap)명") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 4) {
                    ZStack(alignment: .topLeading) {
                        DsImage(url: ExploreFormat.media(space.thumbnailUrl), cornerRadius: DsRadius.card)
                            .frame(maxWidth: .infinity)
                            .frame(height: 204)
                        if space.availableToday {
                            ExplorePill("오늘 예약 가능", tone: .raised)
                                .padding(.top, 14)
                                .padding(.leading, 14)
                        }
                    }
                    .padding(.bottom, 4)

                    Text(specLine)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .lineLimit(1)
                    Text(space.title)
                        .dsTypography(DsType.headingL)
                        .foregroundStyle(DsColor.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ExploreRatingRow(rating: space.ratingAverage, count: space.reviewCount)
                    ExplorePriceText(dailyPrice: space.dailyPrice, large: true)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.card))

            ExploreFavButton(
                isFavorite: isFavorite,
                disabled: favoriteDisabled,
                onPhoto: true,
                iconSize: 24,
                action: onFavorite
            )
            .padding(.top, 6)
            .padding(.trailing, 6)
        }
    }
}

struct ExploreRemovableChip: View {
    let label: String
    let onRemove: () -> Void

    var body: some View {
        Button(action: onRemove) {
            HStack(spacing: 2) {
                Text(label)
                    .dsTypography(DsType.label)
                    .foregroundStyle(DsColor.bg)
                    .lineLimit(1)
                DsIcon(.close, size: 16, color: DsColor.bg)
            }
            .padding(.leading, 16)
            .padding(.trailing, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 40)
            .background(DsColor.text, in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
        .accessibilityLabel("\(label) 조건 빼기")
    }
}

struct ExploreRoundIconButton: View {
    let icon: DsIconName
    let label: String
    var raised = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            DsIcon(icon, size: 22, color: DsColor.text)
                .frame(width: 48, height: 48)
                .background(raised ? DsColor.surfaceRaised : DsColor.surface, in: Circle())
        }
        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
        .accessibilityLabel(label)
    }
}

struct SkeletonSpaceCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DsSkeleton(.box)
                .frame(maxWidth: .infinity)
                .frame(height: 180)
            DsSkeleton(.line).frame(width: 120, height: 12)
            DsSkeleton(.line).frame(width: 240, height: 12)
            DsSkeleton(.line).frame(width: 90, height: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }
}

struct SpaceDetailSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DsSkeleton(.box)
                .frame(maxWidth: .infinity)
                .frame(height: 280)
            VStack(alignment: .leading, spacing: 12) {
                DsSkeleton(.line).frame(width: 90, height: 20)
                DsSkeleton(.line).frame(maxWidth: .infinity, minHeight: 24, maxHeight: 24).padding(.trailing, 60)
                DsSkeleton(.line).frame(width: 140, height: 14)
                DsSkeleton(.box).frame(maxWidth: .infinity, minHeight: 64, maxHeight: 64)
            }
            .padding(DsSpace.gutter)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg.ignoresSafeArea())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("불러오는 중")
    }
}

enum ExploreEquipmentStatus {
    case included, extra, bringOwn, unknown

    var label: String {
        switch self {
        case .included: "포함"
        case .extra: "추가 비용"
        case .bringOwn: "직접 준비"
        case .unknown: "정보 없음"
        }
    }
}

struct ExploreEquipmentRow: View {
    let name: String
    let note: String
    let status: ExploreEquipmentStatus
    let divider: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                    Text(note)
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                let badgeColors: (bg: Color, fg: Color) = {
                    switch status {
                    case .included: (DsColor.pointTint, DsColor.pointText)
                    case .extra: (DsColor.surface, DsColor.text)
                    case .bringOwn: (DsColor.surface, DsColor.textSub)
                    case .unknown: (DsColor.bg, DsColor.textSub)
                    }
                }()
                Text(status.label)
                    .dsTypography(DsType.captionStrong)
                    .foregroundStyle(badgeColors.fg)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(badgeColors.bg, in: Capsule())
                    .overlay {
                        if status == .unknown {
                            Capsule().strokeBorder(DsColor.line, lineWidth: 1)
                        }
                    }
            }
            .padding(.vertical, 12)
            .accessibilityElement(children: .combine)

            if divider {
                DsDivider()
            }
        }
    }
}

extension ExploreActivity {
    var shortLabel: String {
        String(label.prefix { $0 != " " })
    }
}

extension ExploreFilter {
    var activeCount: Int {
        regions.count
            + activities.count
            + facilities.count
            + (negotiable ? 1 : 0)
            + (minPrice > 0 || (maxPrice ?? 0) > 0 ? 1 : 0)
            + (period != nil ? 1 : 0)
            + (people != nil ? 1 : 0)
    }
}
