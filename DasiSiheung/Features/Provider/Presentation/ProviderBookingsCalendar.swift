import SwiftUI

struct ProviderBookingsCalendar: View {
    let rows: [ApplicationSummaryDTO]
    @Binding var selectedDay: Date
    let open: (Int64) -> Void

    private let calendar = ExploreDate.calendar

    var body: some View {
        let month = calendar.dateInterval(of: .month, for: selectedDay)!.start
        let bookings = rows.compactMap { row in row.confirmedPeriod.map { (row: row, period: $0) } }
        let selectedBookings = bookings.filter { $0.period.contains(selectedDay) }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                DsIconButton(.back, accessibilityLabel: "이전 달") { moveMonth(-1, from: month) }
                Text(ExploreDate.format(month, "yyyy년 M월"))
                    .dsTypography(DsType.heading)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                DsIconButton(.chevronRight, accessibilityLabel: "다음 달") { moveMonth(1, from: month) }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
                ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) { weekday in
                    Text(weekday).dsTypography(DsType.caption).foregroundStyle(DsColor.textSub)
                }
                ForEach(0..<(calendar.component(.weekday, from: month) - 1), id: \.self) { _ in
                    Color.clear.accessibilityHidden(true)
                }
                ForEach(0..<(calendar.range(of: .day, in: .month, for: month)?.count ?? 0), id: \.self) { offset in
                    let day = ExploreDate.adding(offset, to: month)
                    let count = bookings.count { $0.period.contains(day) }
                    let selected = day == selectedDay
                    Button {
                        selectedDay = day
                    } label: {
                        VStack(spacing: 4) {
                            Text("\(offset + 1)").dsTypography(DsType.label)
                            Circle().fill(count > 0 ? DsColor.pointText : Color.clear).frame(width: 5, height: 5)
                        }
                        .foregroundStyle(DsColor.text)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? DsColor.pointTint : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ExploreDate.format(day, "M월 d일 EEEE"))
                    .accessibilityValue("확정 예약 \(count)건")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }

            Text("\(ExploreDate.format(selectedDay, "M월 d일")) 예약 \(selectedBookings.count)건")
                .dsTypography(DsType.labelBold)
                .accessibilityAddTraits(.isHeader)
            if selectedBookings.isEmpty {
                Text("이 날짜에 확정된 예약이 없어요")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
            ForEach(selectedBookings.map(\.row), id: \.id) { row in
                Button { open(row.id) } label: {
                    ProviderRequestRow(row: row)
                        .padding(16)
                        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: 16))
            }
        }
        .foregroundStyle(DsColor.text)
    }

    private func moveMonth(_ offset: Int, from month: Date) {
        if let next = calendar.date(byAdding: .month, value: offset, to: month) {
            selectedDay = next
        }
    }
}
