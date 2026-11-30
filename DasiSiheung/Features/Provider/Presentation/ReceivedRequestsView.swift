import SwiftUI

struct ReceivedRequestsView: View {
    @Bindable var model: ProviderModel
    @State private var showsCalendar = false
    @State private var selectedDay = ExploreDate.today

    private var scoped: [ApplicationSummaryDTO] {
        model.requests.filter { model.requestSpaceID == nil || $0.spaceId == model.requestSpaceID }
    }

    private var selectedSpaceTitle: String {
        guard let id = model.requestSpaceID else { return "모든 공간" }
        return model.spaces.first { $0.id == id }?.title ?? "선택한 공간"
    }

    var body: some View {
        let grouped = Dictionary(grouping: scoped, by: \.providerStatus)
        let rows = grouped[model.requestStatus] ?? []
        let showsBookings = model.requestStatus == .approved && showsCalendar

        VStack(spacing: 0) {
            if model.requestSpaceID != nil {
                HStack(spacing: DsSpace.sm) {
                    Text("\(selectedSpaceTitle)의 신청만 보고 있어요")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("전체 공간 보기") {
                        model.requestSpaceID = nil
                    }
                    .dsTypography(DsType.captionBold)
                    .foregroundStyle(DsColor.pointText)
                    .frame(minHeight: 36)
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 8)
            } else if model.spaces.count > 1 {
                HStack {
                    Menu {
                        Button {
                            model.requestSpaceID = nil
                        } label: {
                            Label("모든 공간", systemImage: "checkmark")
                        }
                        ForEach(model.spaces, id: \.id) { space in
                            Button {
                                model.requestSpaceID = space.id
                            } label: {
                                Text(space.title ?? "이름 없는 공간")
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(selectedSpaceTitle)
                                .dsTypography(DsType.label)
                                .foregroundStyle(DsColor.text)
                                .lineLimit(1)
                            DsIcon(.chevronDown, size: 14, color: DsColor.textSub)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 40)
                        .background(DsColor.surfaceRaised, in: Capsule())
                        .overlay {
                            Capsule().strokeBorder(DsColor.line, lineWidth: 1)
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.top, 8)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DsSpace.sm) {
                    ForEach(ProviderRequestStatus.allCases, id: \.self) { status in
                        let selected = model.requestStatus == status
                        let count = grouped[status]?.count ?? 0
                        Button {
                            model.requestStatus = status
                        } label: {
                            Text("\(status.title) \(count)")
                                .dsTypography(selected ? DsType.captionBold : DsType.captionMedium)
                                .foregroundStyle(selected ? DsColor.bg : DsColor.textSub)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(selected ? DsColor.text : DsColor.surface, in: Capsule())
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(DsPressButtonStyle(cornerRadius: DsRadius.pill))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, DsSpace.gutter)
                .padding(.vertical, 6)
            }

            if model.requestStatus == .approved {
                DsPillSegmented(options: ["목록", "달력"], selectedIndex: showsCalendar ? 1 : 0) {
                    showsCalendar = $0 == 1
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("예약 보기")
                .padding(.horizontal, DsSpace.gutter)
                .padding(.bottom, 8)
            }

            if !model.loaded {
                if let error = model.listError {
                    DsErrorState(
                        message: error,
                        title: "목록을 불러오지 못했어요",
                        onRetry: { Task { await model.load() } }
                    )
                    .padding(.horizontal, DsSpace.gutter)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack {
                        DsSpinner(size: 28, color: DsColor.point)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else if !showsBookings && rows.isEmpty && model.listError == nil {
                VStack {
                    Text("\(model.requestStatus.title) 신청이 없어요")
                        .dsTypography(DsType.body)
                        .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ProviderListFeedback(model: model)

                        if showsBookings {
                            ProviderBookingsCalendar(rows: rows, selectedDay: $selectedDay) { model.push(.review($0)) }
                        } else {
                            ForEach(rows, id: \.id) { row in
                                Button {
                                    model.push(.review(row.id))
                                } label: {
                                    requestListRow(row)
                                        .padding(16)
                                        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: 16))
                                }
                                .buttonStyle(DsPressButtonStyle(cornerRadius: 16))
                            }
                        }
                    }
                    .padding(.horizontal, DsSpace.gutter)
                    .padding(.vertical, 12)
                }
                .refreshable { await model.load() }
                .dsScrollEdgeEffect(.all)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DsColor.bg)
        .task { await model.load() }
    }

    private func requestListRow(_ row: ApplicationSummaryDTO) -> some View {
        let start = row.startDate.replacingOccurrences(of: "-", with: ".")
        let end = row.endDate.replacingOccurrences(of: "-", with: ".")
        let warningText: String? = {
            guard row.providerStatus == .pending else { return nil }
            switch row.negotiationStatus {
            case "WAITING_APPLICANT": return "상대 답변 대기 중"
            case "WAITING_PROVIDER": return "제안 답변 필요"
            case "OFFER_REJECTED": return "가격 제안 거절됨"
            case "NONE", "AGREED": return nil
            default: return "가격 협의 중"
            }
        }()

        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(row.applicantName) · 창작자")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(row.spaceTitle) · \(start) ~ \(end)")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                if let warningText {
                    Text(warningText)
                        .dsTypography(DsType.captionBold)
                        .foregroundStyle(DsColor.warning)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(ExploreFormat.won(row.totalPrice))
                .dsTypography(DsType.labelBold)
                .foregroundStyle(DsColor.text)
        }
    }
}
