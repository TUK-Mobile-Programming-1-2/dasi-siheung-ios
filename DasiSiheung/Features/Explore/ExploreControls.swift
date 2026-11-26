import SwiftUI

struct RemoteExploreContent<Value, Content: View>: View {
    let load: () async throws -> Value
    @ViewBuilder let content: (Value) -> Content
    @State private var value: Value?
    @State private var error: String?
    @State private var attempt = 0
    var body: some View {
        Group {
            if let value {
                content(value)
            } else if let error {
                ContentUnavailableView {
                    Label("불러오지 못했어요", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(error)
                } actions: {
                    Button("다시 시도") { attempt += 1 }
                }
            } else {
                ProgressView("불러오는 중")
            }
        }
        .task(id: attempt) {
            guard value == nil else { return }
            error = nil
            do {
                let result = try await load()
                try Task.checkCancellation()
                value = result
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
}

struct ExploreCalendar: View {
    @Environment(\.dismiss) private var dismiss
    let today: Date
    let latest: Date
    let available: Set<Date>?
    let select: (RentalPeriod) -> Void
    @State private var month: Date
    @State private var start: Date?
    @State private var end: Date?
    @State private var message: String?
    private let calendar = ExploreDate.calendar

    init(
        period: RentalPeriod?, latest: Date, available: Set<Date>? = nil, today: Date = ExploreDate.today,
        select: @escaping (RentalPeriod) -> Void
    ) {
        self.latest = latest
        self.available = available
        self.today = today
        self.select = select
        let valid = period.flatMap { $0.valid(today: today, latest: latest, available: available) ? $0 : nil }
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
        NavigationStack {
            VStack(spacing: 16) {
                HStack {
                    Button {
                        move(-1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .disabled(month <= today).accessibilityLabel("이전 달")
                    Spacer()
                    Text(ExploreDate.format(month, "yyyy년 M월")).font(.headline)
                    Spacer()
                    Button {
                        move(1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(calendar.isDate(month, equalTo: latest, toGranularity: .month)).accessibilityLabel("다음 달")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 6) {
                    ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) { Text($0).foregroundStyle(.secondary) }
                    ForEach(0..<(calendar.component(.weekday, from: month) - 1), id: \.self) { _ in
                        Color.clear.frame(height: 38)
                    }
                    ForEach(0..<(calendar.range(of: .day, in: .month, for: month)?.count ?? 0), id: \.self) { offset in
                        let day = ExploreDate.adding(offset, to: month)
                        let disabled = day < today || day > latest || available?.contains(day) == false
                        let selected = selection.map { day >= $0.start && day <= $0.end } ?? false
                        Button {
                            tap(day)
                        } label: {
                            Text("\(offset + 1)").frame(maxWidth: .infinity, minHeight: 38)
                                .foregroundStyle(disabled ? Color.gray : DsColor.text)
                                .background(selected ? DsColor.pointTint : Color.clear)
                                .overlay {
                                    if day == start || day == end { Capsule().stroke(DsColor.point, lineWidth: 2) }
                                }
                        }.disabled(disabled).accessibilityLabel(ExploreDate.format(day, "M월 d일 EEEE"))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                Text(message ?? selection?.short ?? "시작일과 종료일을 선택해 주세요").font(.subheadline)
                Button("선택 완료") {
                    if let selection {
                        select(selection)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent).disabled(selection == nil || message != nil)
                Spacer(minLength: 0)
            }.padding().navigationTitle("이용 기간").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
        }.presentationDetents([.height(490), .large])
    }
}

struct PeopleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var people: Int
    let maxPeople: Int
    let select: (Int) -> Void
    init(_ count: Int, maxPeople: Int, select: @escaping (Int) -> Void) {
        self.maxPeople = maxPeople
        self.select = select
        _people = State(initialValue: min(max(1, count), maxPeople))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("동시 이용 인원").font(.title2.bold())
            Stepper("\(people)명", value: $people, in: 1...maxPeople)
            Button("선택 완료") {
                select(people)
                dismiss()
            }.buttonStyle(.borderedProminent)
        }.padding(24).presentationDetents([.height(230)]).presentationDragIndicator(.visible)
    }
}

struct ExplorePhoto: View {
    let url: URL?
    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                ZStack {
                    DsColor.surface
                    Image(systemName: "photo").foregroundStyle(DsColor.textSub)
                }
            }
        }.clipped()
    }
}

struct PhotoViewer: View {
    let urls: [URL]
    @State var index: Int
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(urls.indices, id: \.self) { i in ZoomPhoto(url: urls[i]).tag(i) }
            }.tabViewStyle(.page)
            Button("닫기") { dismiss() }.buttonStyle(.bordered).foregroundStyle(.white).padding()
        }
    }
}

private struct ZoomPhoto: View {
    let url: URL
    @State private var scale = 1.0
    @GestureState private var magnify = 1.0
    @State private var offset = CGSize.zero
    @GestureState private var drag = CGSize.zero
    var body: some View {
        GeometryReader { geo in
            AsyncImage(url: url) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                ProgressView()
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .scaleEffect(min(4, max(1, scale * magnify)))
            .offset(x: offset.width + drag.width, y: offset.height + drag.height)
            .gesture(
                MagnifyGesture().updating($magnify) { value, state, _ in state = value.magnification }
                    .onEnded { value in
                        scale = min(4, max(1, scale * value.magnification))
                        if scale == 1 { offset = .zero }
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
            ExplorePhoto(url: ExploreFormat.media(space.thumbnailUrl)).frame(width: 86, height: 80)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 5) {
                Text(ExploreRegion(server: space.region).label).font(.caption).foregroundStyle(.secondary)
                Text(space.title).font(.headline).lineLimit(2)
                Text(ExploreFormat.price(space.dailyPrice)).font(.subheadline.bold())
            }
        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
    }
}
