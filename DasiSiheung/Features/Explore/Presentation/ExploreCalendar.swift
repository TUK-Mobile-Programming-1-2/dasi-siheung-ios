import SwiftUI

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
